"""Original provisional aquarium ambience; no external recordings. Independent mixer loops."""
from pathlib import Path
from array import array
import math,random,wave
OUT=Path(__file__).resolve().parents[1]/'Lofi/Resources/Audio'
RATE=24000; SECONDS=20; N=RATE*SECONDS
rng=random.Random(41826)
def save(name,values):
    for j in range(1200):
        a=math.sin(math.pi*j/2400)**2;values[j]*=a;values[-1-j]*=a
    peak=max(map(abs,values));gain=min(1,.6/max(.001,peak))
    pcm=array('h',(round(max(-1,min(1,v*gain))*32767) for v in values))
    with wave.open(str(OUT/f'aquarium-{name}.wav'),'wb') as f:
        f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(pcm.tobytes())
    print(name,SECONDS,'seconds',round(peak*gain,3),flush=True)
writing=[0.0]*N
for _ in range(110):
    start=rng.randrange(N);length=rng.uniform(.06,.23);low=0
    for j in range(int(length*RATE)):
        noise=rng.uniform(-1,1);low+=.22*(noise-low)
        env=math.sin(math.pi*j/(length*RATE))**1.5
        writing[(start+j)%N]+=.20*(noise-low)*env
save('writing',writing)
pump=[];vent=[];deep=[];low=mid=slow=0
for i in range(N):
    t=i/RATE;v=rng.uniform(-1,1);low+=.015*(v-low);mid+=.13*(v-mid);slow+=.002*(v-slow)
    pump.append((.09*math.sin(math.tau*60*t)+.035*math.sin(math.tau*120*t)+.22*low)*(.90+.08*math.sin(math.tau*t/5)))
    vent.append(.34*(mid-low)*(.88+.12*math.sin(math.tau*t/10)))
    deep.append((.09*math.sin(math.tau*40*t)+.045*math.sin(math.tau*65*t)+.65*slow)*(.66+.20*math.sin(math.tau*t/10)+.1*math.sin(math.tau*t/4)))
save('pump',pump);save('vent',vent);save('deep',deep)
bubbles=[0.0]*N
for _ in range(160):
    start=rng.randrange(N);length=rng.uniform(.025,.11);frequency=rng.uniform(420,1250)
    for j in range(int(length*RATE)):
        t=j/RATE;env=math.sin(math.pi*t/length)*math.exp(-t*27)
        bubbles[(start+j)%N]+=.13*env*math.sin(math.tau*(frequency*t+1200*t*t))
save('bubbles',bubbles)
