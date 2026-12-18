#!/usr/bin/env python3
"""Host UI checks with the real Adafruit GFX renderer, plus readable proofs.

python tests/kids/run_ui_tests.py --gfx /path/to/Adafruit_GFX_Library
python tests/kids/run_ui_tests.py --proof-only  # existing test output only

Needs g++, Node.js and Pillow; does not connect to hardware or a network.
"""
from __future__ import annotations
import argparse
import math
from pathlib import Path
import subprocess

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT=Path(__file__).resolve().parents[2]
HERE=Path(__file__).resolve().parent
ASSETS=ROOT/'VIMO_ESP32C3/kids/assets'
RENDERS=HERE/'ui_renders'
SCENES=[('home','Menu'),('chapters','Six ship parts'),('pet','Little friend'),
        ('story','Space explorer'),('pause','Quiet light task'),('ship_ready','Ship complete'),
        ('simon','Signal memory'),('progress','Progress'),('secret','Discovery'),
        ('overlay_0','Welcome'),('overlay_1','Parent setup code'),('overlay_2','Parent PIN'),
        ('overlay_3','Rest break'),('overlay_4','Bedtime'),('overlay_5','Daily limit'),
        ('overlay_6','Storage needs attention'),('overlay_7','PIN cooldown'),
        ('overlay_8','Clock needed'),('overlay_9','Verification in progress')]

def proofs():
    font=ImageFont.truetype(str(ASSETS/'NotoSans-Regular.ttf'),16)
    heading=ImageFont.truetype(str(ASSETS/'NotoSans-Regular.ttf'),25)
    columns=4;rows=math.ceil(len(SCENES)/columns);tile_w=414;tile_h=244
    for language in ('ar','en'):
        sheet=Image.new('RGB',(columns*tile_w+24,rows*tile_h+98),'#f5f2fa')
        draw=ImageDraw.Draw(sheet)
        draw.text((24,17),'VIMO KIDS / '+('ARABIC' if language=='ar' else 'ENGLISH'),font=heading,fill='#3a275b')
        draw.text((24,53),'Actual 128 x 64 GFX frames, enlarged 3x. Host fixtures; not a hardware photograph.',font=font,fill='#756887')
        for i,(scene,label) in enumerate(SCENES):
            path=RENDERS/(language+'_'+scene+'.pbm')
            # PBM stores a set bit as black. OLED set pixels are white on black.
            frame=ImageOps.invert(Image.open(path).convert('L')).resize((384,192),Image.Resampling.NEAREST)
            x=12+(i%columns)*tile_w;y=90+(i//columns)*tile_h
            draw.rounded_rectangle((x,y,x+402,y+232),radius=18,fill='white',outline='#e6def0')
            draw.text((x+12,y+8),label,font=font,fill='#584370')
            sheet.paste(frame,(x+9,y+35))
        sheet.save(ASSETS/('ui-proof-'+language+'.png'))
    # Keep the existing main proof filename as a compact bilingual overview.
    ar=Image.open(ASSETS/'ui-proof-ar.png');en=Image.open(ASSETS/'ui-proof-en.png')
    combined=Image.new('RGB',(ar.width,ar.height+en.height),'#f5f2fa')
    combined.paste(ar,(0,0));combined.paste(en,(0,ar.height))
    combined.save(ASSETS/'ui-proof.png')
    print('Rendered OLED proof sheets (AR/EN), with truthful host-render captions.')

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--proof-only',action='store_true')
    parser.add_argument('--gfx',type=Path,default=ROOT.parent/'tooling/arduino_kids/user/libraries/Adafruit_GFX_Library')
    args=parser.parse_args()
    if not args.proof_only:
        RENDERS.mkdir(parents=True,exist_ok=True)
        binary=HERE/'display_host'
        subprocess.run(['g++','-std=c++11','-DARDUINO=100','-Wall','-Wextra',
            '-I'+str(HERE/'ui_host'),'-I'+str(ROOT/'tests/host'),'-I'+str(args.gfx),
            str(HERE/'test_display.cpp'),str(args.gfx/'Adafruit_GFX.cpp'),'-o',str(binary)],check=True)
        subprocess.run([str(binary),str(RENDERS)],check=True)
        subprocess.run(['node',str(HERE/'test_web_ui.js')],check=True)
    proofs()

if __name__=='__main__':main()
