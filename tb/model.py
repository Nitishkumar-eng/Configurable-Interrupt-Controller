"""Generate per-cycle expectations using sets of one-based source IDs."""
import random
import sys
from pathlib import Path

n, bits = map(int, sys.argv[1:])
ids = set(range(1, n+1))
maximum = (1 << bits)-1
vectors = []

def unpack(x):
    return {i for i in ids if x & (1 << (i-1))}

def pack(s):
    return sum(1 << (i-1) for i in s)

def choose():
    candidates = [i for i in (pending & enabled) - active if ranks[i] > limit]
    return min(candidates, key=lambda i: (-ranks[i], i), default=0)

def cycle(src=0, phase=0, wr=0, addr=0, data=0, strobe=0, reset=False):
    global enabled, edge, pending, active, prev, ranks, limit
    if reset:
        enabled, edge, pending, active, prev = (set() for _ in range(5))
        ranks = dict.fromkeys(ids, 0)
        limit = 0
    high = unpack(src)
    winner = choose()
    reg = {0:pack(enabled),4:pack(edge),8:pack(pending),12:pack(active),
           16:limit,20:winner,32:winner}
    priorities = {64+4*(i-1): i for i in ids}
    reg.update({a:ranks[i] for a,i in priorities.items()})
    mask = sum(255 << (8*b) for b in range(4) if strobe & (1<<b))
    value = data & mask
    error = False
    if phase == 2:
        if wr:
            error = addr not in (0,4,16,20,24,28) and addr not in priorities
            if addr == 20:
                error = value not in active or not strobe & 1
        else:
            error = addr not in reg
    before = (winner, reg.get(addr,0) if phase==2 and not wr else 0,
              int(error),pack(pending),pack(active))
    if not reset:
        arrivals = (high-prev) & edge
        prev = high
        levels = high-edge
        if phase == 2 and not error:
            if not wr and addr == 20 and winner:
                pending.remove(winner)
                active.add(winner)
            if wr:
                if addr==20:
                    active.remove(value)
                elif addr==0:
                    enabled = (enabled-unpack(mask)) | unpack(value)
                elif addr==4:
                    edge = (edge-unpack(mask)) | unpack(value)
                elif addr==24:
                    pending |= unpack(value)
                elif addr==28:
                    pending -= unpack(value)
                elif strobe & 1:
                    if addr==16:
                        limit = value & maximum
                    else:
                        ranks[priorities[addr]] = value & maximum
        pending |= arrivals | (levels-active)
    vectors.append((int(not reset),src,phase,wr,addr,data,strobe,*before,
                    choose(),pack(pending),pack(active)))

def bus(a, d=None, src=0, last=None, st=15):
    for phase in (1,2):
        cycle(last if phase==2 and last is not None else src,
              phase,int(d is not None),a,d or 0,st if d is not None else 0)

cycle(reset=True)
bus(4,1)
bus(0,1)
bus(64,maximum)
cycle(1)
bus(20)
cycle(1)                 # Reassert during service
cycle()
bus(20)
bus(20,1)
bus(20)
bus(20,1)
assert not pending and not active
bus(4,0)
cycle(1)
bus(20,src=1)
bus(20,1,src=1)
assert choose()==1       # Level still high at completion
bus(20)
bus(20,1)
bus(20,1)                # Duplicate completion
bus(20,0)
bus(20,n+1)
bus(4,(1<<n)-1)
bus(0,0)
cycle(1)
cycle()
bus(0,1)
bus(16,maximum)
assert pending and not choose()
bus(16,0)
bus(20,last=1)           # New edge exactly at claim
assert pending==active=={1}
bus(20,1)
bus(28,1,last=1)         # Edge wins over clear
assert pending=={1}
bus(28,1)
for i in sorted(ids):
    bus(60+4*i,maximum)
bus(0,0xffffffff)
bus(24,0xffffffff)
for i in sorted(ids):
    assert choose()==i
    bus(32)
    bus(20)
for i in sorted(ids, reverse=True):
    bus(20,i)
if n>1 and maximum>1:
    bus(64,1)
    bus(24,3)
    assert choose()==2
    bus(20)
    bus(20,2)
    bus(20)
    bus(20,1)
for st in range(16):
    bus(0,0xaaaa5555,st=st)
    bus(0)
    bus(4,0x5555aaaa,st=st)
    bus(4)
for seed in (17,2027,65537):
    r=random.Random(seed)
    cycle(reset=True)
    bus(0,0xffffffff)
    for i in sorted(ids):
        bus(60+4*i,r.randint(1,maximum))
    for _ in range(1500):
        a = r.choice([0,4,8,12,16,20,20,20,24,28,32,3,252,64+4*r.randrange(n)])
        d = None if r.randrange(2)==0 else r.getrandbits(32)
        if a==20 and d is not None and active:
            d = r.choice(sorted(active))
        bus(a,d,r.getrandbits(n),r.getrandbits(n),r.choice([15,15,1,r.randrange(16)]))
    for a in [0,4,8,12,16,32]+[60+4*i for i in sorted(ids)]:
        bus(a)
Path('build/vectors.txt').write_text(''.join(' '.join(f'{v:x}' for v in row)+'\n' for row in vectors))
