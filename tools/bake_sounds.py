#!/usr/bin/env python3
"""Makes every sound in sounds/ from noise and sine waves. Run: python3 tools/bake_sounds.py"""
import math, os, random, struct, sys, wave
from concurrent.futures import ProcessPoolExecutor
SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")

def tone(d, f0, f1, vol=1.0, decay=5.0, attack=0.004, wob=0.0, wobf=20, harm=(1.0,), at=0.0):
    return ("tone", d, f0, f1, vol, decay, attack, wob, wobf, harm, at)
def noise(d, lo0, lo1, vol=1.0, decay=5.0, attack=0.004, high=0.0, at=0.0, swell=False):
    return ("noise", d, lo0, lo1, vol, decay, attack, high, at, swell)
def grains(d, n, f, vol=1.0, at=0.0, size=0.02):
    return ("grains", d, n, f, vol, at, size)

def render(layers, rnd):
    total = max((l[10] if l[0] == "tone" else l[8] if l[0] == "noise" else l[5]) + l[1] for l in layers) + 0.02
    out = [0.0] * int(total * SR)
    for l in layers:
        kind, d = l[0], l[1]
        n = int(d * SR)
        if kind == "tone":
            _, _, f0, f1, vol, decay, attack, wob, wobf, harm, at = l
            ph, o = 0.0, int(at * SR)
            for i in range(n):
                k = i / n; t = i / SR
                ph += f0 * (f1 / f0) ** k * (1 + wob * math.sin(math.tau * wobf * t)) / SR
                env = min(1, t / attack) * math.exp(-decay * k) * min(1, (1 - k) * 12)
                out[o + i] += vol * env * sum(a * math.sin(math.tau * ph * (h + 1)) for h, a in enumerate(harm))
        elif kind == "noise":
            _, _, lo0, lo1, vol, decay, attack, high, at, swell = l
            a = b = h = 0.0; o = int(at * SR)
            for i in range(n):
                k = i / n; t = i / SR
                c = 1 - math.exp(-math.tau * lo0 * (lo1 / lo0) ** k / SR)
                a += c * (rnd.uniform(-1, 1) - a); b += c * (a - b)
                h += (1 - math.exp(-math.tau * high / SR)) * (b - h) if high else 0
                env = math.sin(math.pi * k) ** 2 if swell else min(1, t / attack) * math.exp(-decay * k) * min(1, (1 - k) * 12)
                out[o + i] += vol * env * (b - h) * min(6, 0.6 / math.sqrt(c))
        else:
            _, _, count, f, vol, at, size = l
            for _ in range(count):
                o = int((at + rnd.random() ** 1.5 * (d - size)) * SR); g = f * rnd.uniform(0.6, 1.6); v = vol * rnd.uniform(0.3, 1)
                m = int(size * SR)
                for i in range(m):
                    out[o + i] += v * math.exp(-6 * i / m) * math.sin(math.tau * g * i / SR) * rnd.uniform(0.6, 1)
    return out

S = {
 # name: (loudness, layers)
 "step_troll": (.8, [tone(.16, 85, 42, 1, 5), noise(.12, 500, 200, .5, 6)]),
 "step_tree": (.5, [noise(.07, 2200, 900, .7, 6, high=300), grains(.06, 5, 900, .3)]),
 "jump": (.5, [noise(.2, 500, 1800, .8, 3, .03, high=200)]),
 "land": (.6, [noise(.13, 900, 300, .8, 6), tone(.1, 130, 70, .6, 5)]),
 "land_heavy": (.95, [tone(.4, 80, 32, 1.2, 5), noise(.35, 700, 150, .8, 6), grains(.4, 14, 300, .25)]),
 "dodge": (.6, [noise(.26, 700, 2600, 1, high=400, swell=True)]),
 "dash": (.75, [noise(.5, 600, 3500, 1, high=300, swell=True), grains(.4, 25, 2500, .12)]),
 "whoosh": (.6, [noise(.22, 500, 1500, 1, high=150, swell=True)]),
 "whoosh_big": (.8, [noise(.34, 250, 1100, 1.2, high=80, swell=True), tone(.3, 70, 120, .3, 1, .1)]),
 "hit_troll": (.95, [tone(.2, 170, 55, 1.3, 6), noise(.12, 1800, 400, .9, 7), noise(.05, 6000, 3000, .4, 5)]),
 "hit_tree": (.95, [tone(.14, 260, 110, .9, 6, harm=(1, .5, .3)), grains(.14, 16, 1300, .5), noise(.08, 4000, 1200, .7, 6)]),
 "hit_big": (1., [tone(.5, 110, 28, 1.6, 5), noise(.25, 1200, 200, 1, 6)]),
 "block": (.8, [tone(.2, 420, 300, .7, 7, harm=(1, .6, .4)), noise(.09, 3000, 900, .8, 6)]),
 "guard_break": (1., [noise(.4, 6000, 500, .9, 5), grains(.5, 45, 1500, .4), tone(.4, 300, 60, .9, 5)]),
 "shard": (.55, [noise(.1, 5000, 1800, .8, 6, high=900), tone(.08, 900, 420, .5, 6)]),
 "shard_hit": (.5, [grains(.08, 9, 1900, .6), noise(.05, 5000, 2000, .6, 6)]),
 "throw": (.85, [noise(.4, 200, 1000, 1.2, high=60, swell=True), tone(.35, 95, 60, .5, 2, .05)]),
 "boulder_hit": (1., [tone(.6, 90, 26, 1.6, 5), noise(.5, 1500, 150, 1.1, 6), grains(.7, 40, 420, .35, size=.04)]),
 "sap": (.6, [tone(.22, 180, 480, .9, 3, .01, .15, 26), noise(.15, 900, 500, .5, 5)]),
 "sap_hit": (.75, [tone(.25, 330, 90, .9, 4, .004, .25, 34), noise(.2, 1200, 400, .8, 5)]),
 "roar": (1., [tone(1.1, 120, 62, .9, 2, .07, .1, 31, (1, .8, .7, .5, .4, .3)), noise(1.0, 1300, 500, .8, 2.2, .07, high=150)]),
 "whip": (.85, [noise(.2, 800, 4500, .8, high=500, swell=True), noise(.09, 9000, 3000, 1.3, 7, high=900, at=.15), grains(.2, 14, 1600, .25, at=.15)]),
 "rumble": (.9, [noise(2.2, 160, 90, 1.5, 1.2, .3), grains(2.0, 60, 160, .35, size=.06)]),
 "storm": (.8, [noise(1.2, 900, 4000, .9, high=500, swell=True), grains(1.1, 70, 2300, .15)]),
 "grunt": (.7, [tone(.3, 105, 78, .9, 3, .03, .07, 27, (1, .7, .5, .35)), noise(.2, 600, 400, .3, 3, .03)]),
 "creak": (.6, [grains(.3, 26, 620, .5, size=.03), tone(.28, 240, 330, .35, 2, .04, .12, 19, (1, .6, .4))]),
 "die_troll": (1., [tone(1.3, 135, 38, 1, 2.2, .04, .12, 17, (1, .8, .6, .4)), tone(.6, 60, 26, 1.6, 4, at=.8), noise(.5, 700, 150, .9, 5, at=.8)]),
 "die_tree": (1., [grains(.8, 80, 900, .5, size=.03), tone(.9, 300, 90, .5, 2, .05, .15, 13, (1, .6, .4)), noise(.7, 2500, 250, 1.1, 4, at=.6), tone(.5, 75, 30, 1.3, 4, at=.65)]),
 "count": (.6, [tone(.28, 294, 294, .8, 6, harm=(1, .3, .15))]),
 "fight": (.9, [tone(1.1, 147, 147, .7, 2.5, .03, harm=(1, .7, .5, .4, .2)), tone(1.1, 220, 220, .5, 2.5, .03, harm=(1, .6, .4, .3)), noise(.3, 900, 200, .7, 6)]),
 "round": (.75, [tone(.9, f, f, .5, 4, .01, harm=(1, .5, .25), at=i * .14) for i, f in enumerate((294, 370, 440))]),
 "match": (.85, [tone(1.4, f, f, .5, 3.5, .01, harm=(1, .5, .25), at=i * .16) for i, f in enumerate((294, 370, 440, 587, 740))]),
 "ready": (.35, [tone(.16, 660, 660, .6, 5, harm=(1, .2)), tone(.22, 880, 880, .6, 5, harm=(1, .2), at=.07)]),
 "warn": (.5, [tone(.12, 520, 460, .8, 4, harm=(1, .4)), tone(.12, 520, 460, .8, 4, harm=(1, .4), at=.1)]),
 "slam": (1., [tone(.6, 95, 25, 1.7, 5), noise(.45, 1000, 130, 1.1, 6), grains(.5, 26, 350, .3, size=.03)]),
 "heal": (.5, [tone(1.2, 220, 330, .5, 1.5, .2, .02, 5, (1, .4)), tone(1.0, 330, 440, .4, 1.5, .2, .02, 6, at=.2), grains(1.0, 25, 800, .12, size=.03)]),
 "ward": (.8, [tone(.6, 150, 95, .9, 3, .01, harm=(1, .7, .5, .3)), grains(.4, 26, 520, .4, size=.03)]),
 "wall": (.9, [grains(.6, 60, 480, .5, size=.04), noise(.5, 300, 900, .9, 3, .05), tone(.4, 60, 110, .8, 3, .05)]),
 "trap": (.85, [grains(.16, 22, 1100, .6), tone(.2, 380, 120, .8, 5, harm=(1, .5, .3)), noise(.12, 3500, 700, .7, 6)]),
 "splash": (.8, [noise(.6, 2600, 500, 1, 4, .01, high=200), tone(.25, 420, 130, .4, 4, .01, .2, 24)]),
 "timber": (.95, [grains(1.5, 70, 500, .5, size=.05), tone(1.6, 210, 95, .4, .6, .1, .15, 9, (1, .7, .5))]),
 "howl": (.85, [tone(1.3, 330, 560, .7, .5, .15, .02, 6, (1, .35, .12)), tone(1.2, 280, 470, .5, .5, .2, .02, 5, (1, .3), at=.35)]),
 "bite": (.7, [noise(.09, 3000, 900, .9, 6), tone(.16, 190, 120, .7, 4, .01, .2, 38, (1, .7, .5))]),
 "boing": (.75, [tone(.4, 120, 420, 1, 3, .005, .1, 14, (1, .3)), noise(.08, 900, 400, .5, 6)]),
 "wind": (.7, [noise(2.4, 500, 1400, 1, high=250, swell=True), noise(1.6, 1500, 2600, .5, high=900, at=.4, swell=True)]),
 "roll": (.85, [noise(1.6, 220, 160, 1.4, 1.5, .1), grains(1.5, 50, 210, .5, size=.05)]),
 "grow": (.95, [tone(1.4, 48, 105, 1.2, .8, .2, .08, 9, (1, .8, .5, .3)), noise(1.2, 200, 700, .8, 1, .3)]),
 "dig": (.8, [noise(.9, 700, 180, 1.2, 2.5, .03), grains(.9, 55, 320, .5, size=.04)]),
 "coin": (.5, [tone(.35, 1250, 1250, .6, 6, harm=(1, .5, .3)), tone(.5, 1670, 1670, .6, 6, harm=(1, .5, .3), at=.08)]),
 "mirror": (.7, [tone(.4, 700, 980, .7, 5, harm=(1, .6, .5, .3)), noise(.08, 5000, 2500, .6, 6)]),
 "ice": (.7, [grains(.22, 26, 3200, .5), tone(.25, 1900, 1300, .4, 6, harm=(1, .5, .4)), noise(.1, 7000, 3000, .5, 6, high=1500)]),
 "freeze": (.85, [grains(.6, 60, 2600, .35), tone(.7, 900, 2100, .45, 2, .05, .03, 23, (1, .5, .3)), noise(.6, 3000, 8000, .6, high=1500, swell=True)]),
 "shatter": (.95, [grains(.7, 90, 2800, .5), noise(.3, 9000, 2500, 1, 5, high=1200), tone(.4, 1500, 700, .4, 5, harm=(1, .6, .5)), tone(.25, 180, 60, .8, 6)]),
 "breath": (.75, [noise(1.3, 1500, 4200, 1, high=700, swell=True), noise(1.2, 400, 700, .6, high=100, swell=True)]),
 "avalanche": (1., [noise(2.8, 220, 420, 1.6, .8, .5, high=30), noise(2.6, 1800, 900, .5, 1, .4, high=500), grains(2.6, 90, 170, .4, size=.06)]),
 "bird": (.45, [tone(.09, 3300, 4100, .6, 2, .01, .03, 60), tone(.1, 3900, 3200, .6, 2, .01, .03, 60, at=.11), tone(.14, 3500, 4300, .5, 2, .01, .04, 60, at=.23)]),
 "flutter": (.55, [noise(.07, 900, 2000, .9, high=300, at=i * .085, swell=True) for i in range(6)]),
 "berry": (.6, [noise(.1, 1600, 500, .9, 6), tone(.12, 420, 150, .7, 5, .004, .2, 30), grains(.09, 6, 900, .3)]),
 "thunder": (1., [noise(.12, 10000, 4000, 1.6, 4, high=600), noise(1.9, 900, 90, 1.5, 2.6, .01), tone(1.0, 70, 26, 1.2, 3), grains(1.6, 40, 130, .4, at=.15, size=.06)]),
 "click": (.4, [grains(.03, 3, 1200, .8, size=.02)]),
}

def bake(name):
    loud, layers = S[name]
    x = render(layers, random.Random(name))
    peak = max(map(abs, x)) or 1
    x = [math.tanh(1.6 * v / peak) / math.tanh(1.6) * loud * .92 for v in x]
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in x))
    rms = math.sqrt(sum(v * v for v in x) / len(x))
    return f"{name} {len(x)/SR:.2f}s rms {rms:.2f}"

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(4) as p:
        print("  ".join(p.map(bake, [n for n in S if len(sys.argv) < 2 or n in sys.argv[1:]])))
