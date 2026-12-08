#include "strata/poly/kernels.hpp"
#include "qwen4_kernels.hpp"
#include <cuda_runtime.h>

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <stdexcept>
#include <vector>

namespace {
using namespace strata::poly;
static_assert(sizeof(block_q4_0)==18);
void checked(cudaError_t code) {
    if(code!=cudaSuccess) throw std::runtime_error(cudaGetErrorString(code));
}
template <class T> struct Buf {
    T* p=nullptr;
    size_t n;
    explicit Buf(size_t n_) : n(n_) { checked(cudaMalloc(&p,n*sizeof(T))); }
    ~Buf() { if(p) cudaFree(p); }
    void upload(const std::vector<T>& x) { checked(cudaMemcpy(p,x.data(),n*sizeof(T),cudaMemcpyHostToDevice)); }
    std::vector<T> fetch() const {
        std::vector<T> v(n);
        checked(cudaMemcpy(v.data(),p,n*sizeof(T),cudaMemcpyDeviceToHost));
        return v;
    }
};
std::vector<block_q4_0> pack(const std::vector<float>& v) {
    std::vector<block_q4_0> q(v.size()/32);
    for(size_t b=0;b<q.size();++b) {
        const float* x=v.data()+32*b;
        float sel=0;
        for(int j=0;j<32;j++)
            if(std::fabs(x[j])>std::fabs(sel) || (std::fabs(x[j])==std::fabs(sel) && x[j]>sel))
                sel=x[j];
        const float d=sel/-8.f,id=d!=0?1.f/d:0.f;
        q[b].d=std::bit_cast<uint16_t>(static_cast<_Float16>(d));
        for(int j=0;j<16;j++) {
            const int lo=std::clamp(int(x[j]*id+8.5f),0,15),hi=std::clamp(int(x[j+16]*id+8.5f),0,15);
            q[b].qs[j]=static_cast<uint8_t>(lo|(hi<<4));
        }
    }
    return q;
}
float val(const std::vector<block_q4_0>& a,size_t i) {
    const auto& b=a[i/32]; const unsigned l=unsigned(i%32),v=b.qs[l&15u];
    return float(std::bit_cast<_Float16>(b.d))*float(int(l<16?v&15u:v>>4)-8);
}
void sample(const char* name,int d,int pos,int count,int win,int ring,bool prompt,bool sparse=false,bool split=false) {
    const int hk=2,hq=8,cache=ring?ring:pos+count,n=hk*d;
    const float s=1.f/std::sqrt(float(d));
    std::vector<float> k(cache*n),v(k.size()),q(count*hq*d);
    for(size_t i=0;i<k.size();i++) {
        k[i]=float(int((i*31+i/23)%171)-83)/64.f;
        v[i]=float(int((i*11+i/47)%155)-79)/64.f;
    }
    // Explicit opposing equal maxima in the first row exercises the CUDA tie rule.
    k[0]=3; k[1]=-3;
    for(size_t i=0;i<q.size();i++) q[i]=float(int((i*7+i/11)%113)-56)/64.f;
    auto ek=pack(k),ev=pack(v);
    Buf<float> dk(k.size()),dv(v.size()),dq(q.size()),dy(q.size());
    Buf<block_q4_0> pk(ek.size()),pv(ev.size());
    dk.upload(k);dv.upload(v);dq.upload(q);
    cudaStream_t stream; checked(cudaStreamCreate(&stream));
    store_q4(dk.p,pk.p,n,0,cache,stream);store_q4(dv.p,pv.p,n,0,cache,stream);
    Kvq8 ka,va;ka.packed_q4=pk.p;va.packed_q4=pv.p;
    // Deliberately pass null FP16/Q8 K/V and workspace: the packed branch
    // must not touch or allocate any expanded cache.
    std::vector<std::vector<int32_t>> selected(count);
    for(int t=0;t<count;t++) {
        const int hi=pos+t,lo=win?std::max(0,hi-win+1):0;
        for(int key=lo;key<=hi;key++)
            if(!sparse || (key%3 != 1) || key==hi) selected[t].push_back(key);
    }
    if(sparse) {
        const int cap=pos+count,nchunks=(cap+63)/64;
        std::vector<int32_t> ids(count*cap,-1),sizes(count);
        for(int t=0;t<count;t++) {
            sizes[t]=static_cast<int32_t>(selected[t].size());
            std::copy(selected[t].begin(),selected[t].end(),ids.begin()+t*cap);
        }
        Buf<int32_t> di(ids.size()),dc(sizes.size());
        Buf<float> part(size_t(count)*hq*nchunks*(d+2));
        di.upload(ids);dc.upload(sizes);
        q4_qsa_attend(dq.p,nullptr,nullptr,ka,va,di.p,cap,dc.p,dy.p,split?part.p:nullptr,
                      split?part.n:0,d,hq,hk,count,s,ring,stream);
        checked(cudaStreamSynchronize(stream));
    } else if(prompt)
        attend_batch(nullptr,dq.p,nullptr,nullptr,pos,count,nullptr,0,nullptr,dy.p,
                     d,hq,hk,s,stream,win,ring,false,ka,va);
    else
        attend(dq.p,nullptr,nullptr,pos,count,nullptr,count,dy.p,d,hq,hk,s,stream,
               win,ring,false,nullptr,0,0,ka,va);
    checked(cudaStreamSynchronize(stream));
    auto y=dy.fetch();auto ak=pk.fetch();auto av=pv.fetch();
    checked(cudaStreamDestroy(stream));
    const bool bytes=std::memcmp(ek.data(),ak.data(),ek.size()*18)==0 &&
                     std::memcmp(ev.data(),av.data(),ev.size()*18)==0;
    double max_error=0;
    for(int t=0;t<count;t++) for(int h=0;h<hq;h++) {
        const size_t query=size_t(t*hq+h)*d; const int kp=h/(hq/hk);
        const auto& sel=selected[t];
        std::vector<double> weights(sel.size()); double peak=-1e99;
        for(size_t i=0;i<sel.size();i++) {
            const int r=sel[i];
            const size_t off=size_t((ring?r%ring:r)*hk+kp)*d;
            double dot=0;for(int j=0;j<d;j++) dot+=double(q[query+j])*val(ek,off+j);
            weights[i]=dot*s;peak=std::max(peak,weights[i]);
        }
        double sum=0;for(double& w:weights){w=std::exp(w-peak);sum+=w;}
        for(int j=0;j<d;j++) {
            double acc=0;for(size_t i=0;i<sel.size();i++) {
                const int r=sel[i];
                const size_t off=size_t((ring?r%ring:r)*hk+kp)*d;
                acc+=weights[i]*val(ev,off+j);
            }
            if(!std::isfinite(y[query+j])) throw std::runtime_error("nonfinite result");
            max_error=std::max(max_error,std::fabs(acc/sum-y[query+j]));
        }
    }
    std::printf("%s head_dim=%d pos=%d queries=%d windows=%d ring=%d packed_bytes=%zu exact_storage=%s max_abs=%.8g\n",
                name,d,pos,count,win,ring,ek.size()*36,bytes?"yes":"no",max_error);
    if(!bytes || max_error>0.0002) throw std::runtime_error("packed KV correctness failed");
}
}

int main() {
    sample("decode",256,19,1,0,0,false);
    sample("prefill",64,5,8,0,0,true);
    sample("split",128,279,1,0,0,false);
    sample("ring",256,313,1,30,32,false);
    sample("qsa-batch",256,136,8,0,0,false,true,false);
    sample("qsa-split-ring",256,210,2,110,128,false,true,true);
    return 0;
}
