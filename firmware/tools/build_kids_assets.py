#!/usr/bin/env python3
"""Build deterministic, shaped AR/EN OLED assets and the self-contained parent page.

Requires Pillow with libraqm, and fontTools. Uses only bundled OFL font sources;
no network and no run-time Arabic shaping on the ESP32. Run from any directory:
    python tools/build_kids_assets.py
The page's compact WOFF subset is embedded, not fetched from a CDN.
"""
from __future__ import annotations
import base64
import io
import json
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, features
from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
KIDS = ROOT / 'VIMO_ESP32C3' / 'kids'
ASSETS = KIDS / 'assets'

# Text IDs are owned by the pure game contract. The generator fails if a new
# game label lacks either translation; firmware never silently falls back.
TEXT = {
 'None': ('', ''),
 'KidsHome': ('عالم فيمو', 'VIMO KIDS'),
 'Pet': ('صديقي', 'My little friend'),
 'Explorer': ('المستكشف', 'Little explorer'),
 'Simon': ('ذاكرة الإشارات', 'Signal memory'),
 'Mission': ('مهمة اليوم', 'Today’s mission'),
 'Progress': ('إنجازاتي', 'My discoveries'),
 'Parents': ('الأهل', 'Parents'),
 'ChooseTouch': ('زر: التالي · لمس: اختر', 'Button: next · touch: pick'),
 'BackHold': ('لمس مطوّل: رجوع', 'Hold head: back'),
 'TouchContinue': ('المس للمتابعة', 'Touch to continue'),
 'Feed': ('وجبة صغيرة', 'Feed'),
 'Play': ('نلعب معًا', 'Play together'),
 'Rest': ('نرتاح قليلًا', 'A little rest'),
 'Teach': ('حركة جديدة', 'Teach a trick'),
 'PetHappy': ('صديقك سعيد برؤيتك', 'Happy to see you'),
 'PetFed': ('شكرًا على الوجبة', 'Thanks for the snack'),
 'PetPlayed': ('لعبنا وقتًا ممتعًا', 'That was fun together'),
 'PetResting': ('صديقك يستريح الآن', 'Your friend is resting'),
 'PetRested': ('مستعد لاكتشاف جديد', 'Ready to discover'),
 'PetFull': ('شبع صديقك الآن', 'Your friend is full'),
 'PetNeedsRest': ('حان وقت راحة صغيرة', 'Time for a little rest'),
 'PetGrowing': ('صديقك يكبر مع العناية', 'Care helps your friend grow'),
 'TrickWave': ('تلويحة', 'Wave'),
 'TrickSpin': ('دورة مرحة', 'Happy spin'),
 'TrickBow': ('تحية', 'A little bow'),
 'Practice': ('نتدرّب معًا', 'Practice together'),
 'TrickLearned': ('تعلّمنا حركة جديدة', 'A new trick learned'),
 'TrickKnown': ('نعرف هذه الحركة', 'We know this trick'),
 'Chapter1': ('خريطة القطع', 'Parts map'),
 'Chapter2': ('جسر القمر', 'Moon bridge'),
 'Chapter3': ('حديقة الكواكب', 'Planet garden'),
 'Chapter4': ('منارة الطاقة', 'Energy beacon'),
 'Chapter5': ('مكتبة النجوم', 'Star library'),
 'Chapter6': ('قمة الإقلاع', 'Launch summit'),
 'ChapterLocked': ('هذا الفصل ينتظر تقدمك', 'Keep exploring to unlock'),
 'ChapterDone': ('اكتشفت هذا الفصل', 'You explored this chapter'),
 'Story1': ('ضاعت ست قطع من سفينتي. نرتّب لنجد الأولى.', 'My ship lost six parts. Tidy up to find the first.'),
 'Story2': ('قطعة خلف جسر القمر. كرّر الإشارات لنعبر.', 'A part waits past the moon bridge. Repeat the signs.'),
 'Story3': ('قطعة في حديقة الكواكب. انظر حولك لنجدها.', 'A part hides in the planet garden. Look around.'),
 'Story4': ('المنارة تدلنا على قطعة. ننتظر ضوءها بهدوء.', 'The beacon will show a part. Wait calmly for its light.'),
 'Story5': ('قطعة في مكتبة النجوم. رتّب إشارات الطريق.', 'A part waits in the star library. Follow the signs.'),
 'Story6': ('آخر قطعة على القمة. ساعد غيرك لنستعيدها.', 'One last part at the summit. Help someone to find it.'),
 'TaskTidy': ('ضع شيئًا في مكانه، ثم المس الرأس.', 'Put one thing in its place, then touch the head.'),
 'TaskPattern': ('كرّر إشارات الزر واللمس بالترتيب.', 'Repeat the button and touch signs in order.'),
 'TaskObserve': ('عدّ ثلاثة أشياء حولك، ثم المس الرأس.', 'Count three things nearby, then touch the head.'),
 'TaskPause': ('شاهد الضوء بهدوء لثماني ثوانٍ.', 'Watch the light quietly for eight seconds.'),
 'TaskSort': ('كرّر الإشارات الأربع كما ظهرت.', 'Repeat the four signs in the order shown.'),
 'TaskHelp': ('افعل مساعدة صغيرة، ثم المس الرأس.', 'Do a small helpful thing, then touch the head.'),
 'StoryComplete': ('استعدنا قطعة للسفينة', 'One ship part recovered'),
 'SimonWatch': ('راقب الإشارات', 'Watch the signs'),
 'SimonRepeat': ('الآن دورك', 'Now your turn'),
 'SimonWin': ('تذكّرت الترتيب', 'You remembered the order'),
 'SimonRetry': ('نجرّب مرة أخرى', 'Let’s try again'),
 'SimonTimeout': ('خذ وقتك وحاول مجددًا', 'Take your time. Try again.'),
 'DailyCare': ('اعتن بصديقك اليوم', 'Care for your friend today'),
 'DailyStory': ('أكمل مهمة من القصة', 'Complete a story task'),
 'DailySimon': ('تذكّر تسلسلًا صحيحًا', 'Remember one sequence'),
 'DailyReady': ('مهمتك اكتملت', 'Your mission is complete'),
 'DailyClaimed': ('أخذت مكافأة اليوم', 'Today’s reward is collected'),
 'DailyClock': ('نحتاج وقتًا صحيحًا أولًا', 'Set the clock first'),
 'XPAndBadges': ('خطواتك وشاراتك', 'Your progress and badges'),
 'SurpriseStar': ('نجمة صغيرة لك', 'A little star for you'),
 'SurpriseVisit': ('صديقك جاء ليحيّيك', 'Your friend says hello'),
 'SecretHint': ('المس مرتين، ثم اضغط الزر', 'Touch twice, then button'),
 'SecretFound': ('اكتشفت السر', 'You found the secret'),
 'BadgeCare': ('صديق لطيف', 'Kind friend'),
 'BadgeMemory': ('ذاكرة منتبهة', 'Mindful memory'),
 'BadgeExplorer': ('مستكشف صغير', 'Little explorer'),
 'BadgeTeacher': ('معلّم لطيف', 'Kind teacher'),
 'BadgeSecret': ('سر جميل', 'Secret finder'),
}

OVERLAY = {
 'Welcome': ('مرحبًا بك', 'Welcome, explorer'),
 'EntryBody': ('لعب واكتشاف مع فيمو', 'Discover with VIMO'),
 'ParentSetup': ('إعداد الأهل', 'Parent setup'),
 'OpenParentPage': ('افتح صفحة الأهل', 'Open the parent page'),
 'CodeTemporary': ('رمز تأكيد مؤقت', 'Temporary setup code'),
 'ParentPin': ('رمز الأهل', 'Parent PIN'),
 'PinIncorrect': ('الرمز غير صحيح', 'Incorrect PIN'),
 'PinControls': ('زر: رقم · لمس: التالي', 'Button: digit · touch: next'),
 'RestTime': ('وقت الاستراحة', 'A little break'),
 'RestBody': ('نلتقي بعد قليل', 'See you in a little while'),
 'Bedtime': ('حان وقت النوم', 'Time to rest'),
 'BedtimeBody': ('نراك بعد الراحة', 'See you after your rest'),
 'DailyLimit': ('أحسنت اليوم', 'Well done today'),
 'DailyBody': ('انتهى وقت اللعب اليوم', 'Today’s playtime is complete'),
 'Tomorrow': ('نلتقي غدًا', 'See you tomorrow'),
 'HelpTitle': ('نحتاج مساعدة', 'We need a little help'),
 'StorageBody': ('اطلب من الأهل مراجعة فيمو', 'Ask a parent to check VIMO'),
 'WaitTitle': ('انتظر قليلًا', 'Please wait'),
 'RetryLater': ('ثم حاول مرة أخرى', 'Then try again'),
 'ClockTitle': ('نضبط الوقت أولًا', 'Let’s set the clock'),
 'ClockBody': ('افتح صفحة الأهل لضبط الساعة', 'Open the parent page to set the time'),
 'ClockHint': ('اللعب ينتظر وقتًا صحيحًا', 'Play needs the correct time'),
 'Level': ('مستوى', 'Level'),
 'XP': ('نقطة', 'XP'),
 'Button': ('زر', 'Button'),
 'Touch': ('لمس', 'Touch'),
 'Locked': ('مقفل', 'Locked'),
 'RepeatSigns': ('كرّر الإشارات', 'Repeat the signs'),
 'Processing': ('جارٍ التحقق', 'Checking your request'),
 'ShipReady': ('اكتملت السفينة. هيا ننطلق!', 'The ship is ready. Let’s launch!'),
}

HINTS = {'ChooseTouch','BackHold','TouchContinue','SecretHint'}
PARAGRAPHS = {key for key in TEXT if key.startswith('Story') or key.startswith('Task')}

def font(language: str, size: int):
    name = 'NotoSansArabic-Regular.ttf' if language == 'ar' else 'NotoSans-Regular.ttf'
    return ImageFont.truetype(str(ASSETS/name),size,layout_engine=ImageFont.Layout.RAQM)

def raster(text: str, language: str, *, paragraph=False, hint=False):
    if not text:
        return Image.new('1',(1,1))
    width, max_height = (118,34) if paragraph else (118,10 if hint else 12)
    direction = 'rtl' if language == 'ar' else 'ltr'
    for size in range(12 if language=='ar' else 11,7,-1):
        f=font(language,size)
        lines=[]
        if paragraph:
            current=''
            for word in text.split():
                attempt=(current+' '+word).strip()
                if f.getlength(attempt,direction=direction)>width and current:
                    lines.append(current);current=word
                else:current=attempt
            if current:lines.append(current)
        else:lines=[text]
        bounds=[f.getbbox(line,direction=direction) for line in lines]
        line_height=max(box[3]-box[1] for box in bounds)
        height=len(lines)*line_height+max(0,len(lines)-1)*2
        actual_width=max(box[2]-box[0] for box in bounds)
        if actual_width<=width and height<=max_height:break
    else:
        raise ValueError('Text does not fit OLED: '+text)
    image=Image.new('L',(max(1,actual_width),max(1,height)))
    draw=ImageDraw.Draw(image)
    for row,(line,box) in enumerate(zip(lines,bounds)):
        draw.text(((actual_width-(box[2]-box[0]))//2-box[0],row*(line_height+2)-box[1]),line,font=f,fill=255,direction=direction)
    # No dithering: stable 1-bit text, never a gray fringe on the OLED.
    return image.point(lambda value:255 if value>=100 else 0,'1')

def packed(image):
    width,height=image.size
    out=bytearray(((width+7)//8)*height)
    for y in range(height):
        for x in range(width):
            if image.getpixel((x,y)):out[y*((width+7)//8)+x//8]|=128>>(x%8)
    return bytes(out)

def icon(name):
    im=Image.new('1',(16,16));d=ImageDraw.Draw(im)
    def line(points,width=1):d.line(points,fill=1,width=width)
    if name=='None':return im
    if name in ('Pet','Touch'):
        d.rounded_rectangle((2,4,13,13),3,outline=1);line((5,8,5,10));line((10,8,10,10));line((5,2,5,4));line((10,2,10,4))
        if name=='Touch':line((7,0,7,3));line((6,0,8,0))
    elif name=='Food':
        line((2,8,13,8));d.arc((2,3,13,14),0,180,fill=1);line((5,3,5,5));line((9,2,9,5))
    elif name=='Ball':d.ellipse((2,2,13,13),outline=1);line((3,4,11,12));line((11,3,4,12))
    elif name=='Moon':d.ellipse((3,1,13,13),fill=1);d.ellipse((7,-1,15,10),fill=0);d.point((2,3),fill=1)
    elif name in ('Star','Gift'):
        if name=='Star':d.polygon([(8,1),(10,5),(14,6),(11,9),(12,14),(8,11),(3,14),(4,9),(1,6),(6,5)],outline=1)
        else:d.rectangle((3,6,12,14),outline=1);line((8,6,8,14));d.rectangle((2,4,13,7),outline=1);d.ellipse((4,1,8,5),outline=1);d.ellipse((8,1,12,5),outline=1)
    elif name=='Map':line((1,4,5,2,10,4,14,2,14,12,10,14,5,12,1,14,1,4));line((5,2,5,12));line((10,4,10,14))
    elif name=='Leaf':d.ellipse((3,1,13,12),outline=1);line((2,14,10,5));line((5,11,5,7));line((8,8,11,8))
    elif name=='Bridge':line((1,12,14,12));line((3,4,3,13));line((12,4,12,13));d.arc((3,1,12,9),0,180,fill=1);line((6,7,6,12));line((9,7,9,12))
    elif name=='Book':line((1,3,6,2,8,4,10,2,14,3,14,13,10,12,8,14,6,12,1,13,1,3));line((8,4,8,14))
    elif name=='Light':d.polygon([(6,6),(10,6),(12,14),(4,14)],outline=1);d.rectangle((5,2,11,6),outline=1);line((2,4,0,4));line((14,4,15,4));line((8,0,8,1))
    elif name=='Mountain':line((0,14,6,3,10,9,12,5,15,14,0,14));line((4,7,6,8,8,6))
    elif name=='Memory':d.rounded_rectangle((1,2,7,13),2,outline=1);d.rounded_rectangle((9,2,14,13),2,outline=1);d.ellipse((3,5,5,8),fill=1);line((11,5,11,9))
    elif name=='Button':d.rounded_rectangle((3,1,12,14),3,outline=1);d.ellipse((5,5,10,10),fill=1)
    elif name=='Trophy':d.rectangle((4,2,11,7),outline=1);d.arc((4,4,11,10),0,180,fill=1);line((2,3,2,7,5,9));line((13,3,13,7,10,9));line((8,10,8,13));line((4,14,12,14))
    elif name=='Lock':d.rounded_rectangle((3,6,12,14),2,outline=1);d.arc((5,1,10,11),180,360,fill=1);d.point((8,10),fill=1);line((8,10,8,12))
    elif name=='Wave':line((1,9,3,5,6,11,9,4,12,10,14,6),2)
    elif name=='Spin':d.arc((2,2,13,13),35,320,fill=1);line((12,2,13,6,9,5))
    elif name=='Bow':d.ellipse((6,1,10,5),outline=1);line((7,6,4,11,11,13));line((4,11,2,14))
    else:raise ValueError('Unknown icon '+name)
    return im

def pet(frame):
    im=Image.new('1',(32,26));d=ImageDraw.Draw(im)
    d.rounded_rectangle((2,4,29,23),7,outline=1)
    d.polygon([(5,7),(4,0),(12,5)],outline=1)
    d.polygon([(20,5),(27,0),(26,7)],outline=1)
    if frame==2:
        d.line((8,13,12,13),fill=1,width=2);d.line((20,13,24,13),fill=1,width=2)
    else:
        shift=1 if frame==1 else 0
        d.rounded_rectangle((8+shift,10,12+shift,16),2,fill=1)
        d.rounded_rectangle((20+shift,10,24+shift,16),2,fill=1)
    d.line((14,19,16,20,18,19),fill=1)
    if frame==3:d.point((5,17),fill=1);d.point((27,17),fill=1)
    return im

def explorer(frame):
    # Original 1-bit space explorer: helmet, visor, backpack and two-step walk.
    im=Image.new('1',(24,28));d=ImageDraw.Draw(im)
    d.rounded_rectangle((3,1,20,17),7,outline=1)
    d.rounded_rectangle((6,5,17,13),3,outline=1)
    d.point((9,9),fill=1);d.point((14,9),fill=1)
    d.line((10,12,13,12),fill=1)
    d.rectangle((7,18,17,23),outline=1);d.rectangle((2,18,5,23),outline=1)
    d.rectangle((10,19,14,21),outline=1)
    d.line((18,19,22,17 if frame==1 else 22),fill=1)
    d.line((9,23,6 if frame==1 else 9,27),fill=1,width=2)
    d.line((15,23,18 if frame==1 else 15,27),fill=1,width=2)
    return im

def array(name,data):
    rows=[','.join('0x%02x'%x for x in data[i:i+24]) for i in range(0,len(data),24)]
    return 'static const uint8_t '+name+'[] VIMO_KIDS_FLASH = {\n'+',\n'.join(rows)+'\n};\n'

def enum_values(source,name):
    body=re.search(r'enum class '+name+r'\s*:\s*uint8_t\s*\{(.*?)\};',source,re.S).group(1)
    body=re.sub(r'//[^\n]*','',body)
    return [value.strip().split('=')[0].strip() for value in body.split(',') if value.strip()]

def main():
    if not features.check('raqm'):raise SystemExit('Pillow must include libraqm for correct Arabic shaping.')
    contract=(KIDS/'KidsGameTypes.h').read_text()
    ids=enum_values(contract,'TextId');ids.remove('Count')
    if set(ids)!=set(TEXT):raise ValueError('Missing or stale text IDs: '+str(set(ids)^set(TEXT)))
    icons=enum_values(contract,'Icon')
    blob=bytearray();entries=[];preview=[]
    for language,index in [('ar',0),('en',1)]:
        table=[]
        for name in ids:
            image=raster(TEXT[name][index],language,paragraph=name in PARAGRAPHS,hint=name in HINTS)
            table.append((len(blob),*image.size));blob.extend(packed(image));preview.append((language+' / '+name,image))
        entries.append(table)
    overlays=[]
    for language,index in [('ar',0),('en',1)]:
        table=[]
        for name,pair in OVERLAY.items():
            image=raster(pair[index],language,paragraph=name in {'StorageBody','ClockBody','DailyBody','EntryBody'},hint=name in {'PinControls','CodeTemporary','ClockHint'})
            table.append((len(blob),*image.size));blob.extend(packed(image));preview.append((language+' / '+name,image))
        overlays.append(table)
    out=['#pragma once\n#include <stdint.h>\n#include <stddef.h>\n#include "KidsGameTypes.h"\n#ifdef ARDUINO\n#include <pgmspace.h>\n#define VIMO_KIDS_FLASH PROGMEM\n#else\n#define VIMO_KIDS_FLASH\n#endif\n',
         '// Generated by tools/build_kids_assets.py. Bundled Noto fonts: SIL OFL.\nnamespace vimo_kids_assets {\nstruct Bitmap { uint32_t offset; uint8_t width, height; };\n',
         'enum class UiText : uint8_t { '+', '.join(OVERLAY)+', Count };\n',array('textData',blob)]
    for name,tables in [('texts',entries),('overlays',overlays)]:
        out.append('static const Bitmap '+name+'[2]['+str(len(tables[0]))+'] VIMO_KIDS_FLASH = {\n')
        for table in tables:out.append('{'+','.join('{%d,%d,%d}'%item for item in table)+'},\n')
        out.append('};\n')
    out.append('static_assert(sizeof(texts[0])/sizeof(Bitmap)==static_cast<size_t>(vimo_kids::TextId::Count),"Every TextId needs a shaped asset");\n')
    out.append('static const uint8_t icons['+str(len(icons))+'][32] VIMO_KIDS_FLASH = {\n')
    for name in icons:out.append('{'+','.join('0x%02x'%x for x in packed(icon(name)))+'}, // '+name+'\n')
    out.append('};\nstatic const uint8_t petFrames[4][104] VIMO_KIDS_FLASH = {\n')
    for frame in range(4):out.append('{'+','.join('0x%02x'%x for x in packed(pet(frame)))+'},\n')
    out.append('};\nstatic const uint8_t explorerFrames[2][84] VIMO_KIDS_FLASH = {\n')
    for frame in range(2):out.append('{'+','.join('0x%02x'%x for x in packed(explorer(frame)))+'},\n')
    out.append('};\n} // namespace vimo_kids_assets\n')
    (KIDS/'KidsTextAssets.h').write_text(''.join(out))
    # Human-readable, lossless proof sheet of every rendered string.
    cell_w,cell_h,columns=276,74,4
    sheet=Image.new('RGB',(columns*cell_w,((len(preview)+columns-1)//columns)*cell_h),'#f4f1f8')
    d=ImageDraw.Draw(sheet);label=ImageFont.truetype(str(ASSETS/'NotoSans-Regular.ttf'),10)
    for i,(name,image) in enumerate(preview):
        x=(i%columns)*cell_w+8;y=(i//columns)*cell_h+5
        d.text((x,y),name,fill='#544769',font=label)
        tile=Image.new('RGB',(256,48),'#121019')
        expanded=image.convert('L').resize((image.width*2,image.height*2),Image.Resampling.NEAREST)
        # Tall paragraphs need their own two-line proof; use original pixels at 1x.
        if expanded.height>48:expanded=image.convert('L')
        tile.paste('#f8f4ff',((256-expanded.width)//2,(48-expanded.height)//2),expanded)
        sheet.paste(tile,(x,y+18))
    sheet.save(ASSETS/'text-proof.png')
    subset_font=TTFont(str(ASSETS/'NotoSansArabic-Regular.ttf'),recalcTimestamp=False)
    opts=subset.Options();opts.recalc_timestamp=False;opts.layout_features=['*'];opts.flavor='woff';opts.desubroutinize=True
    worker=subset.Subsetter(options=opts)
    worker.populate(unicodes=list(range(0x20,0x7f))+list(range(0x600,0x700))+list(range(0x750,0x780))+list(range(0x8a0,0x900))+list(range(0xfb50,0xfe00))+list(range(0xfe70,0xff00)))
    worker.subset(subset_font);subset_font.flavor='woff';buffer=io.BytesIO();subset_font.save(buffer)
    webfont=buffer.getvalue();(ASSETS/'parent-font.woff').write_bytes(webfont)
    html=(ASSETS/'parent_page.html').read_text().replace('__VIMO_KIDS_FONT_WOFF__',base64.b64encode(webfont).decode())
    if ')VIMOKIDS"' in html:raise ValueError('Raw-string delimiter collision')
    header='#pragma once\n#ifdef ARDUINO\n#include <pgmspace.h>\n#else\n#ifndef PROGMEM\n#define PROGMEM\n#endif\n#endif\n// Generated, self-contained local page; no external assets or persistent login.\nstatic const char KIDS_PARENT_PAGE[] PROGMEM = R"VIMOKIDS('+html+')VIMOKIDS";\n'
    (KIDS/'KidsWebPage.h').write_text(header)
    (ASSETS/'asset-manifest.json').write_text(json.dumps({'generator':'tools/build_kids_assets.py','text_ids':len(ids),'overlay_texts':len(OVERLAY),'text_bitmap_bytes':len(blob),'icons':len(icons),'webfont_bytes':len(webfont),'html_bytes':len(html.encode()),'arabic_shaping':'Pillow libraqm','pixel_format':'MSB-first row-major 1bpp; each row padded to whole byte','license':'SIL Open Font License 1.1; OFL.txt'},indent=2)+'\n')
    print('Built',len(ids),'AR/EN labels;',len(blob),'text bytes;',len(webfont),'WOFF bytes;',len(html.encode()),'web-page bytes.')

if __name__=='__main__':main()
