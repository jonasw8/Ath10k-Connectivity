#!/usr/bin/env python3
"""Check the real bridging header's C ABI independently of the macOS SDK."""
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
header = root / 'Ath10k Connectivity/Driver/AthAgentSecurity.h'
with tempfile.TemporaryDirectory() as directory:
    tmp = Path(directory)
    (tmp / 'Foundation').mkdir()
    (tmp / 'Foundation/Foundation.h').write_text('''#pragma once
typedef signed char BOOL;
#define NS_ASSUME_NONNULL_BEGIN
#define NS_ASSUME_NONNULL_END
#ifdef __cplusplus
class NSXPCConnection;
#else
typedef struct NSXPCConnection NSXPCConnection;
#endif
''')
    include = '#include "' + str(header) + '"\n'
    (tmp / 'definition.cpp').write_text(include + 'BOOL AthAgentPeerTrusted(NSXPCConnection *p) { return p != nullptr; }\n')
    (tmp / 'caller.c').write_text(include + 'int main(void) { return AthAgentPeerTrusted((NSXPCConnection *)0); }\n')
    cxx = os.environ.get('CXX', 'c++')
    cc = os.environ.get('CC', 'cc')
    subprocess.run([cxx, '-std=c++17', '-I', str(tmp), '-c', str(tmp/'definition.cpp'), '-o', str(tmp/'definition.o')], check=True)
    subprocess.run([cc, '-I', str(tmp), '-c', str(tmp/'caller.c'), '-o', str(tmp/'caller.o')], check=True)
    subprocess.run([cxx, str(tmp/'definition.o'), str(tmp/'caller.o'), '-o', str(tmp/'linkage')], check=True)
    subprocess.run([str(tmp/'linkage')], check=True)
print('AthAgentPeerTrusted C/C++ linkage passed using the production bridging header; macOS build remains separate.')
