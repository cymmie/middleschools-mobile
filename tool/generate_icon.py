from PIL import Image, ImageDraw
import os
# Approved presentation is source of truth. Crop central icon exactly.
import base64,io
raw=base64.b64decode(open('tool/approved_icon.b64').read())
icon=Image.open(io.BytesIO(raw)).convert('RGB').resize((1024,1024),Image.LANCZOS)
# Full-bleed black behind rounded corners for launcher masks.
base=Image.new('RGB',(1024,1024),(5,5,5))
mask=Image.new('L',(1024,1024),0)
ImageDraw.Draw(mask).rounded_rectangle([0,0,1023,1023],radius=225,fill=255)
base.paste(icon,(0,0),mask)
os.makedirs('assets/icon',exist_ok=True)
base.save('assets/icon/icon-1024.png')
base.resize((512,512),Image.LANCZOS).save('assets/icon/icon-512.png')
for name,size in {'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}.items():
    folder=f'android/app/src/main/res/mipmap-{name}'
    os.makedirs(folder,exist_ok=True)
    im=base.resize((size,size),Image.LANCZOS)
    im.save(f'{folder}/ic_launcher.png')
    im.save(f'{folder}/ic_launcher_round.png')
    # Adaptive foreground: approved icon inset in safe zone on black.
    fg=Image.new('RGB',(size,size),(5,5,5))
    inner=int(size*0.82)
    fg.paste(base.resize((inner,inner),Image.LANCZOS),((size-inner)//2,(size-inner)//2))
    fg.save(f'{folder}/ic_launcher_foreground.png')
print('approved icons generated')
