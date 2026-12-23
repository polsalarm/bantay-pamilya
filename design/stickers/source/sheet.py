from PIL import Image,ImageDraw,ImageFont,ImageFilter
import subprocess
subprocess.run(['node','source/draw.cjs'],check=True)
names='nainom-na tapos-ngayon pitong-araw mabuti okay-lang hindi-maganda ako-ang-titingin salamat tatawag-ako pahinga pamilya wala-pang-balita'.split()
sheet=Image.new('RGB',(1320,1190))
d=ImageDraw.Draw(sheet)
for y in range(1190):
 t=y/1190
 d.line((0,y,1320,y),tuple(round(a+(b-a)*t) for a,b in zip((209,231,254),(243,248,255))))
def label(x,y,s,size,b=True,anchor='mm',color='#101114'):
 d.text((x,y),s,font=ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial'+(' Bold' if b else '')+'.ttf',size),anchor=anchor,fill=color)
label(54,62,'Bantay Pamilya',42,anchor='lm')
label(1266,62,'MANGGA    /    12 STICKERS',19,anchor='rm',color='#126449')
for i,n in enumerate(names):
 f=n+'.png'
 a=Image.open(f).convert('RGBA')
 mask=a.getchannel('A').filter(ImageFilter.GaussianBlur(16)).point(lambda v:255 if v>=6 else 0).filter(ImageFilter.GaussianBlur(1.3))
 im=Image.new('RGBA',a.size,'white');im.putalpha(mask);im.alpha_composite(a);im.save(f)
 print(n,im.getbbox())
 assert im.size==(1024,1024) and all(im.getpixel((x,y))[3]==0 for x in (0,1023) for y in (0,1023))
 x=189+314*(i%4);y=125+291*(i//4)
 d.rounded_rectangle((x-140,y-12,x+140,y+257),32,'#f8fcff')
 for w,left,top in [(222,x-111,y),(64,56+104*i,1094)]:
  b=im.resize((w,w),Image.Resampling.LANCZOS)
  shadow=b.getchannel('A').filter(ImageFilter.GaussianBlur(w*.022)).point(lambda v:v*.17)
  sheet.paste('#274673',(left,top+int(w*.02),left+w,top+int(w*.02)+w),shadow)
  sheet.paste(b,(left,top),b)
 label(x,y+230,n.replace('-',' ').capitalize(),21)
label(54,1044,'64 px',21,anchor='lm')
d.line((138,1044,1266,1044),'#b8d0e8',2)
sheet.save('sheet.png')
