#include "../Ath10k Connectivity/Driver/ScanFreshness.hpp"
#include <cassert>
#include <cstdio>
int main(){AthApp::ScanFreshness s;
assert(!s.observe(0,false,false,false));assert(s.observe(0,true,false,false));assert(s.valid);
assert(!s.observe(0,true,false,false));s.accepted();assert(!s.valid);
assert(!s.observe(0,true,false,false));assert(s.pending);
assert(!s.observe(1,false,false,false));assert(!s.observe(1,true,true,false));assert(!s.valid&&!s.pending);
s.accepted();assert(!s.observe(2,true,false,true));assert(!s.valid);
s.accepted();assert(s.observe(3,true,false,false));assert(s.valid&&!s.pending);
assert(!s.observe(3,true,false,false));s.accepted();assert(!s.observe(4,false,false,false));assert(s.observe(4,true,false,false));
s.generation=0xffffffff;s.accepted();assert(s.observe(0,true,false,false));
assert(!s.observe(0,true,true,false) && !s.valid);
puts("Scan freshness: initial cache, rejected/incomplete, failed, cancelled, success, duplicate and generation wrap passed.");}
