#include <errno.h>
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/types.h>

int main(int argc,char **argv) {
    char *end=NULL;
    if(argc!=2) return 2;
    errno=0;
    long n=strtol(argv[1],&end,10);
    if(errno || !end || *end || n<=0 || n>2147483647L) return 2;
    struct rusage_info_v4 out={0};
    if(proc_pid_rusage((pid_t)n,RUSAGE_INFO_V4,(rusage_info_t*)&out)!=0) return 1;
    printf("%llu\n",(unsigned long long)out.ri_phys_footprint);
    return 0;
}
