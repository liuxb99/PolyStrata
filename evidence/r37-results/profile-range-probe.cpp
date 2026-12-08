#include "profile_range.hpp"
int main() {
    strata::poly::ProfileRange prefill("poly.prefill");
    prefill.finish();
    prefill.finish();
    { strata::poly::ProfileRange decode("poly.decode"); }
    return 0;
}