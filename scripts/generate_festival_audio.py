"""Original soft festival loops, synthesized locally; no third-party samples.
These are provisional app sounds, independently mixed rather than frame-synced Foley.
"""
from array import array
from pathlib import Path
import math, random, wave
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'Lofi/Resources/Audio'
RATE=24000
SECONDS=32
N=RATE*SECONDS
rng=random.Random(271201)

def save(name, samples):
    edge=int(RATE*.035)
    for i in range(edge):
        a=math.sin(i/edge*math.pi/2)**2
        samples[i]*=a;samples[-1-i]*=a
    peak=max(map(abs,samples)) or 1
    gain=min(1,.68/peak)
    pcm=array('h',(round(max(-1,min(1,x*gain))*32767) for x in samples))
    with wave.open(str(OUT/f'{name}.wav'),'wb') as f:
        f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(pcm.tobytes())
    rms=math.sqrt(sum((v*gain)**2 for v in samples)/len(samples))
    print(name, '32s', 'peak',round(peak*gain,3),'rms',round(rms,4),flush=True)

def taiko(values, start, strength=1, small=False):
    length=.42 if small else .9
    f=157 if small else 76
    for j in range(int(length*RATE)):
        t=j/RATE;attack=1-math.exp(-t*1000)
        pitch=f*t+1.8*(1-math.exp(-t*42))
        body=.38*math.sin(math.tau*pitch)*math.exp(-t*(12 if small else 6))
        skin=.09*math.sin(math.tau*f*1.59*t)*math.exp(-t*19)
        tap=rng.uniform(-1,1)*.10*math.exp(-t*85)
        values[(int(start*RATE)+j)%N]+=strength*attack*(body+skin+tap)

# Quiet, muffled drum phrases from beyond the gate; no early flute reveal.
distant=[0.0]*N
for bar in range(4):
    for beat,strength in [(0,.50),(1.5,.23),(3,.40),(4.5,.18)]:
        taiko(distant,bar*8+.4+beat,strength)
low=0.0
for i,v in enumerate(distant):
    low+=.07*(v-low);distant[i]=low*.85
save('festival-distant',distant)
# A restrained near-field taiko pattern with space between phrases.
drums=[0.0]*N
for bar in range(4):
    for beat,strength in [(0,.85),(.75,.46),(1.5,.65),(3,.9),(3.75,.40),(5,.52),(6.5,.75)]:
        taiko(drums,bar*8+.25+beat,strength,small=beat in (.75,3.75,5))
save('festival-taiko',drums)
# Airy pentatonic flute in C, compatible with Night Signal's harmony.
flute=[0.0]*N
phrases=[[(0,1.0,76),(1.2,.7,79),(2.2,1.4,81),(4.2,1.1,79),(5.6,1.2,76)],
         [(0,1.3,74),(1.6,1.0,76),(3.0,1.2,79),(4.7,1.5,74)],
         [(0,1.0,72),(1.4,1.0,76),(3.0,1.5,79),(5.2,1.3,81)],
         [(0,1.5,79),(2,1.0,76),(3.5,1.1,74),(5,1.7,72)]]
for bar,phrase in enumerate(phrases):
    for offset,duration,midi in phrase:
        start=bar*8+.3+offset;f=440*2**((midi-69)/12)
        for j in range(int(duration*RATE)):
            t=j/RATE;env=min(1,t/.10,max(0,(duration-t)/.22))
            phase=math.tau*f*t+.04*math.sin(math.tau*t*4.6)
            tone=math.sin(phase)+.16*math.sin(phase*2)+.035*math.sin(phase*3)
            noise=rng.uniform(-1,1)*.08
            value=.20*env*(tone+noise)
            k=int(start*RATE)+j
            flute[k%N]+=value
            flute[(k+int(.15*RATE))%N]+=value*.09
save('festival-flute',flute)
# A close, steady kettle breath and soft boiling bubbles, not rain/waterfalls.
kettle=[0.0]*N
low=mid=0.0
for i in range(N):
    t=i/RATE;noise=rng.uniform(-1,1)
    low+=.018*(noise-low);mid+=.16*(noise-mid)
    kettle[i]=(.10*(mid-low)+.065*low)*(.8+.12*math.sin(math.tau*t/8)+.06*math.sin(math.tau*t/3.2))
for _ in range(110):
    start=rng.uniform(.1,31.8);duration=rng.uniform(.045,.14);f=rng.uniform(150,360)
    for j in range(int(duration*RATE)):
        t=j/RATE;env=math.sin(math.pi*t/duration)*math.exp(-t*18)
        kettle[(int(start*RATE)+j)%N]+=.11*env*math.sin(math.tau*(f*t+70*t*t))
save('festival-kettle',kettle)
# Distant nonverbal crowd bed and sparse wooden sandals, no intelligible speech.
crowd=[0.0]*N
low=0.0
for i in range(N):
    t=i/RATE;low+=.012*(rng.uniform(-1,1)-low)
    breathing=.55+.18*math.sin(math.tau*t/8)+.10*math.sin(math.tau*t/6.4)
    crowd[i]=low*.34*breathing
for start in [1,1.65,5.4,6.1,10,10.7,16.2,16.9,21.5,22.2,27.2,27.9]:
    for j in range(int(.13*RATE)):
        t=j/RATE
        crowd[(int(start*RATE)+j)%N]+=.16*(1-math.exp(-t*1200))*math.exp(-t*55)*(math.sin(math.tau*390*t)+rng.uniform(-1,1)*.28)
for start in [3,11,19,26]:
    length=1.7
    for j in range(int(length*RATE)):
        t=j/RATE;env=math.sin(math.pi*t/length)**2
        crowd[(int(start*RATE)+j)%N]+=.018*env*(math.sin(math.tau*173*t)+.25*math.sin(math.tau*346*t))*(.65+.35*math.sin(math.tau*t*3))
save('festival-crowd',crowd)
