#pragma once
#include <cstdint>
namespace AthApp {
// An accepted request invalidates freshness until a different generation succeeds.
struct ScanFreshness {
    bool seen=false,valid=false,pending=false;uint32_t generation=0,requestedFrom=0;
    void accepted(){pending=true;requestedFrom=generation;valid=false;}
    bool observe(uint32_t gen,bool complete,bool failed,bool cancelled){
        if(!complete){valid=false;return false;}
        if(pending && gen==requestedFrom)return false;
        const bool changed=!seen || gen!=generation;
        if(failed || cancelled)valid=false;
        if(changed){seen=true;generation=gen;pending=false;valid=!failed&&!cancelled;return valid;}
        return false;
    }
};
}
