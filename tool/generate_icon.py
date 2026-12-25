from PIL import Image, ImageDraw
import os
sizes={'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}
def draw(size):
    im=Image.new('RGBA',(size,size),(0,0,0,0)); d=ImageDraw.Draw(im); s=size
    d.rounded_rectangle([0,0,s-1,s-1],radius=int(s*0.22),fill=(11,11,11,255))
    d.polygon([(s*0.5,s*0.22),(s*0.82,s*0.38),(s*0.5,s*0.54),(s*0.18,s*0.38)],fill=(255,255,255,255))
    d.pieslice([s*0.32,s*0.42,s*0.68,s*0.68],0,180,fill=(255,255,255,255))
    d.line([s*0.78,s*0.42,s*0.78,s*0.58],fill=(255,255,255,255),width=max(2,int(s*0.03)))
    d.ellipse([s*0.84,s*0.34,s*0.92,s*0.42],fill=(255,197,49,255))
    d.polygon([(s*0.5,s*0.72),(s*0.28,s*0.64),(s*0.2,s*0.66),(s*0.2,s*0.82),(s*0.5,s*0.88)],fill=(255,255,255,255))
    d.polygon([(s*0.5,s*0.72),(s*0.72,s*0.64),(s*0.8,s*0.66),(s*0.8,s*0.82),(s*0.5,s*0.88)],fill=(255,255,255,255))
    for i,col in enumerate([(255,77,77,255),(255,197,49,255),(34,197,94,255)]):
        d.arc([s*0.08,s*(0.62+i*0.05),s*0.92,s*(1.05+i*0.05)],20,160,fill=col,width=max(2,int(s*0.025)))
    return im
for name,size in sizes.items():
    folder=f'android/app/src/main/res/mipmap-{name}'
    os.makedirs(folder,exist_ok=True)
    im=draw(size)
    im.save(f'{folder}/ic_launcher.png'); im.save(f'{folder}/ic_launcher_round.png'); im.save(f'{folder}/ic_launcher_foreground.png')
os.makedirs('assets/icon',exist_ok=True)
draw(512).save('assets/icon/icon-512.png')
print('icons generated')
