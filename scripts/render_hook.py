#!/usr/bin/env python3
"""Render a quiet, ten-second Looksee launch hook with Pillow and FFmpeg."""
from pathlib import Path
import math, subprocess
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'promo'
W, H, FPS, SECONDS = 1280, 720, 30, 10
ICON = ROOT / 'Looksee/Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512.png'
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'

def font(size, bold=False): return ImageFont.truetype(BOLD if bold else FONT, size)
def ease(x): return x*x*(3-2*x)
def rounded(draw, box, radius, fill, outline=None, width=1): draw.rounded_rectangle(box, radius, fill=fill, outline=outline, width=width)

def make_frame(t):
    # Deliberately restrained warm-paper to ink palette; no rapid flashing.
    paper=(247,243,235); ink=(27,25,24); red=(176,55,41); cream=(255,251,245)
    phase = min(5, int(t / 1.67)); local = (t - phase*1.67)/1.67
    bg = [ink, paper, (53,30,27), (236,230,218), (29,27,26), red][phase]
    im=Image.new('RGB',(W,H),bg); d=ImageDraw.Draw(im,'RGBA')
    light = phase in (1,3)
    fg=ink if light else cream
    # soft spotlight and fine grain-like lines keep the scenes from feeling static
    for rad in range(420, 0, -14):
        a=max(0, int(3*(1-rad/420)))
        d.ellipse((W/2-rad, H/2-rad*.65, W/2+rad, H/2+rad*.65), fill=(255,255,255,a))
    offset=int((t*8)%48)
    for y in range(-48+offset,H,48): d.line((0,y,W,y), fill=(*fg[:3],7), width=1)
    # Device scene: recognizable Mac menu bar and mirror popover, gently drifting in.
    if phase in (0,1,2,3,4):
        p=ease(min(1,max(0,local*1.3))); x=int(196+(1-p)*70); y=105
        shadow=Image.new('RGBA',(W,H)); sd=ImageDraw.Draw(shadow); rounded(sd,(x+7,y+10,x+890,y+520),32,(0,0,0,110))
        im=Image.alpha_composite(im.convert('RGBA'),shadow.filter(ImageFilter.GaussianBlur(18))); d=ImageDraw.Draw(im,'RGBA')
        rounded(d,(x,y,x+890,y+510),28,(37,36,35,255), (255,255,255,45),2)
        rounded(d,(x,y,x+890,y+40),28,(55,53,51,255)); d.rectangle((x,y+20,x+890,y+40),fill=(55,53,51,255))
        for i,c in enumerate([(244,95,87),(245,188,67),(72,190,95)]): d.ellipse((x+17+i*20,y+13,x+29+i*20,y+25),fill=(*c,255))
        d.text((x+374,y+12),'Looksee',font=font(14,True),fill=(238,235,231,230))
        # Mirror preview with warm radial glow, nested inside a clear app panel.
        rounded(d,(x+26,y+62,x+864,y+477),20,(23,22,22,255))
        for r in range(190,20,-3):
            a=int(2+10*(1-r/190)); d.ellipse((x+445-r,y+267-r*.62,x+445+r,y+267+r*.62),fill=(176,55,41,a))
        # abstract camera silhouette, not a fabricated screenshot
        d.ellipse((x+371,y+130,x+519,y+278),fill=(236,223,207,230))
        d.rounded_rectangle((x+322,y+245,x+568,y+430),radius=90,fill=(98,69,57,220))
        d.ellipse((x+401,y+176,x+414,y+189),fill=(35,32,30,255)); d.ellipse((x+476,y+176,x+489,y+189),fill=(35,32,30,255))
        d.arc((x+414,y+188,x+476,y+238),10,170,fill=(119,52,43,255),width=4)
        rounded(d,(x+339,y+427,x+551,y+464),18,(0,0,0,168),(255,255,255,30))
        d.text((x+356,y+437),'◉   CAMERA     ◉   SNAP     ⚙',font=font(14,True),fill=(255,251,245,245))
        # menu bar icon fixed on device frame
        rounded(d,(x+742,y+46,x+856,y+82),13,(176,55,41,255))
        d.text((x+758,y+53),'◉ Looksee',font=font(13,True),fill=(255,255,255,255))
    # Central product mark is pinned for the full film, with a subtle badge for legibility.
    icon=Image.open(ICON).convert('RGBA').resize((94,94),Image.Resampling.LANCZOS)
    badge=Image.new('RGBA',(126,126)); bd=ImageDraw.Draw(badge); bd.ellipse((0,0,126,126),fill=(22,20,19,226),outline=(255,255,255,90),width=2)
    im=im.convert('RGBA'); im.alpha_composite(badge,(W//2-63,H//2-63)); im.alpha_composite(icon,(W//2-47,H//2-47))
    d=ImageDraw.Draw(im,'RGBA')
    captions=['BEFORE THE CALL','A MIRROR, RIGHT HERE','YOUR CAMERA. YOUR SPACE.','CHECK THE FRAME','FEEL READY','LOOKSEE'][phase]
    # Captions animate up gently and always leave breathing room around the mark.
    ty=int(630+(1-ease(min(1,local*1.4)))*12)
    box=d.textbbox((0,0),captions,font=font(27,True)); d.text(((W-(box[2]-box[0]))/2,ty),captions,font=font(27,True),fill=(*fg[:3],244),stroke_width=0)
    if phase == 5:
        d.text((W//2,ty+39),'A quick look before you go on camera.',font=font(16),fill=(255,255,255,230),anchor='ma')
    # top label progresses into a final name card
    if phase < 5:
        d.text((64,54),'LOOK GOOD. FEEL READY.',font=font(13,True),fill=(*fg[:3],180))
        d.text((W-64,54),'MACOS 14+',font=font(13,True),fill=(*fg[:3],180),anchor='ra')
    # tiny timeline treatment gives the cut rhythm without overstimulating motion
    d.rounded_rectangle((64,H-20,W-64,H-15),radius=3,fill=(255,255,255,45))
    d.rounded_rectangle((64,H-20,64+int((W-128)*t/SECONDS),H-15),radius=3,fill=(*red,240))
    return im.convert('RGB')

OUT.mkdir(exist_ok=True)
raw=OUT/'hook-frames.rgb'
with raw.open('wb') as f:
    for frame in range(FPS*SECONDS): f.write(make_frame(frame/FPS).tobytes())
video=OUT/'looksee-hook.mp4'
subprocess.run(['ffmpeg','-y','-v','error','-f','rawvideo','-pixel_format','rgb24','-video_size',f'{W}x{H}','-framerate',str(FPS),'-i',str(raw),'-an','-c:v','libx264','-preset','slow','-crf','20','-pix_fmt','yuv420p','-movflags','+faststart','-t',str(SECONDS),str(video)],check=True)
raw.unlink()
print(video)
