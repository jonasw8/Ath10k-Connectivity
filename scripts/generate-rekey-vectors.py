#!/usr/bin/env python3
"""Independent IEEE RSN fixtures (Python HMAC + cryptography RFC3394).
Only fixture regeneration needs cryptography. The C++ suite uses committed bytes.
"""
import hashlib, hmac, pathlib, re
from cryptography.hazmat.primitives.keywrap import aes_key_wrap
root = pathlib.Path(__file__).resolve().parents[1]
original = (root / 'tests/security_vectors.inc').read_text()
def source(name):
    return bytes(int(n) for n in re.search(r'v_' + name + r'\[\]=\{([^}]+)', original)[1].split(','))
pmk, sta, ap, rsn, ptk = (source(n) for n in ('pmk', 'sta', 'ap', 'rsn', 'ptk'))
snonce = bytes(range(51, 83)); anonce = bytes(range(128, 160)); gtk = bytes(range(160, 176))
def derive():
    data = min(sta, ap) + max(sta, ap) + min(snonce, anonce) + max(snonce, anonce)
    return b''.join(hmac.new(pmk, b'Pairwise key expansion\0' + data + bytes([i]), hashlib.sha1).digest() for i in range(3))[:48]
new_ptk = derive()
def frame(info, replay, key=ptk, nonce=b'\0'*32, payload=b'', index=2, group=gtk, outbound=False, rsc=9):
    wrapped = payload == b'wrap'
    if wrapped:
        plain = rsn + bytes([221,22,0,15,172,1,index,0]) + group + b'\xdd\x00'
        plain += b'\0' * (-len(plain) % 8)
        payload = aes_key_wrap(key[16:32], plain)
    packet = bytearray(99 + len(payload)); packet[0:2] = b'\x02\x03'
    packet[2:4] = (len(packet)-4).to_bytes(2,'big');packet[4] = 2
    packet[5:7] = info.to_bytes(2,'big');packet[7:9] = (0 if outbound else 16).to_bytes(2,'big')
    packet[9:17] = replay.to_bytes(8,'big');packet[17:49] = nonce
    if wrapped: packet[65:71] = rsc.to_bytes(6,'little')
    packet[97:99] = len(payload).to_bytes(2,'big');packet[99:] = payload
    if info & 0x100:packet[81:97] = hmac.new(key[:16],packet,hashlib.sha1).digest()[:16]
    return (ap+sta if outbound else sta+ap) + b'\x88\x8e' + packet
vectors = {
    'new_gtk':gtk, 'new_ptk':new_ptk,
    'group_new':frame(0x1382,5,payload=b'wrap'),
    'group_new_ack':frame(0x302,5,outbound=True),
    'group_same':frame(0x1382,6,payload=b'wrap'),
    'group_other_index':frame(0x1382,7,payload=b'wrap',index=3),
    'pair1':frame(0x8a,10,nonce=anonce),
    'pair2':frame(0x10a,10,key=new_ptk,nonce=snonce,payload=rsn,outbound=True),
    'pair3':frame(0x13ca,11,key=new_ptk,nonce=anonce,payload=b'wrap'),
    'pair4':frame(0x30a,11,key=new_ptk,outbound=True),
    'group_after_pair':frame(0x1382,12,key=new_ptk,payload=b'wrap',group=bytes(range(176,192)),index=3),
}
(root/'tests/rekey_vectors.inc').write_text('// Generated independently by scripts/generate-rekey-vectors.py\n' + ''.join('static const uint8_t r_'+name+'[]={'+','.join(map(str,value))+'};\n' for name,value in vectors.items()))
