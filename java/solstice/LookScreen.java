package solstice;
import net.minecraft.client.gui.GuiGraphicsExtractor;
import net.minecraft.client.gui.components.*;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.network.chat.Component;
import static solstice.Look.*;

public final class LookScreen extends Screen {
    private int page, x,y,w,extra;
    private Button compareButton;
    private static final String[] PAGES={"Lighting","Shadows","Sky","Volumes","Water","Diving","Camera","Weather","Detail","Waves","Grade","Lens"};
    private static final int[][] GROUP={{0,21,22,3,71,73,101},{1,20,19,2,50,72,102},{6,7,25,18,70,103,104},{4,5,24,26,68,69,106},{8,31,9,28,89,90,100},{10,11,29,30,107},{12,13,14,23,75,84},{16,17,48,49,27,15},{32,33,34,35,74,79},{36,37,38,39},{40,41,42,43,51},{44,45,46,47,85,88},{52,53,54,55,56,57},{58,59,60,61,62,63},{64,65,66,67,76,77,91},{80,81,82,83,78,86,87},{92,93,94,105,95},{96,97,98,99}};
    public LookScreen(){super(Component.literal("Solstice"));}
    private Button btn(String name,int left,int top,int width,Runnable run){
        return addRenderableWidget(Button.builder(Component.literal(name),b->run.run()).bounds(left,top,width,20).build());
    }
    protected void init(){
        if(page>=12){initGrade();return;}
        w=Math.min(390,width-12); x=(width-w)/2; extra=GROUP[page].length>4?22:0; y=(height-206)/2;
        if(page==11 || GROUP[page].length>6){extra+=22;y=(height-228)/2;}
        for(int i=0;i<PAGES.length;i++){
            int t=i;
            btn(PAGES[i],x+(i%6)*w/6,y+22+(i/6)*21,w/6-2,()->{page=t;rebuildWidgets();}).active=i!=page;
        }
        for(int i=0;i<GROUP[page].length;i++){
            int index=GROUP[page][i], left=x+(i%2)*(w/2), top=y+68+(i/2)*22;
            if(i==GROUP[page].length-1 && i%2==0 && page!=10 && page!=2)left+=w/4;
            if(index==100)btn("Water style   "+switch(values[100]){
                case 0 -> "Solstice"; case 1 -> "SEUS Renewed"; default -> "SEUS PTGI";
            }+"  >",x,top,w-2,()->{
                int[] next=values.clone();next[100]=(next[100]+1)%3;values=next;rebuildWidgets();
            });
            else if(index==23)btn(mapper(),left,top,w/2-2,()->{
                int[] next=values.clone();next[23]=(next[23]+1)%3;values=next;rebuildWidgets();
            });
            else {
                var control=addRenderableWidget(new Control(left,top,w/2-2,index));
                if(index==84)control.active=values[23]!=2;
                if(index==40)control.active=values[23]==0;
            }
        }
        if(page==2)btn("Cloud layers  >",x+w/2,y+134,w/2-2,()->{page=15;rebuildWidgets();});
        if(page==11)btn("Film & light  >",x,y+134,w-2,()->{page=16;rebuildWidgets();});
        if(page==10)btn("Color grading  >",x+w/2,y+112,w/2-2,()->{page=12;rebuildWidgets();});
        for(int i=0;i<3;i++){
            int n=i;
            btn(NAMES[i],x+i*w/3,y+extra+117,w/3-2,()->{values=PRESETS[n].clone();enabled=true;water=true;rebuildWidgets();});
        }
        btn(enabled?"Effects: On":"Effects: Off",x,y+extra+144,w/3-2,()->{enabled=!enabled;rebuildWidgets();});
        btn(water?"Water: On":"Water: Off",x+w/3,y+extra+144,w/3-2,()->{water=!water;rebuildWidgets();});
        btn("Done",x+2*w/3,y+extra+144,w/3-2,this::onClose);
    }
    // Keep the landscape visible when the player is adjusting a grade.
    private void initGrade(){
        x=10; w=Math.min(162,width-20); extra=page==14?21:0; y=(height-218-extra)/2;
        if(page>=16){
            btn("Film",x,y+20,w/2-1,()->{page=16;rebuildWidgets();}).active=page!=16;
            btn("Light",x+w/2+1,y+20,w/2-1,()->{page=17;rebuildWidgets();}).active=page!=17;
            for(int i=0;i<GROUP[page].length;i++)
                addRenderableWidget(new Control(x,y+41+21*i,w,GROUP[page][i]));
            compareButton=btn(compareLight?"Show effects":"Bypass effects",x,y+147,w,()->{
                compareLight=!compareLight;rebuildWidgets();
            });
            btn("Reset this tab",x,y+170,w,()->{
                int[] next=values.clone();
                for(int index:GROUP[page])next[index]=PRESETS[0][index];
                values=next;compareLight=false;rebuildWidgets();
            });
            btn("Back",x,y+195,w/2-1,()->{compareLight=false;page=11;rebuildWidgets();});
            btn("Done",x+w/2+1,y+195,w/2-1,this::onClose);
            return;
        }
        if(page==15){
            for(int i=0;i<GROUP[page].length;i++)
                addRenderableWidget(new Control(x,y+20+21*i,w,GROUP[page][i]));
            btn("Reset layers",x,y+171,w,()->{
                int[] next=values.clone();
                for(int index:GROUP[page])next[index]=PRESETS[0][index];
                values=next;rebuildWidgets();
            });
            btn("Back",x,y+extra+195,w/2-1,()->{page=2;rebuildWidgets();});
            btn("Done",x+w/2+1,y+extra+195,w/2-1,this::onClose);
            return;
        }
        btn("Color",x,y+18,w/3-1,()->{page=12;rebuildWidgets();}).active=page!=12;
        btn("Toning",x+w/3+1,y+18,w/3-2,()->{page=13;rebuildWidgets();}).active=page!=13;
        btn("Auto",x+2*w/3+1,y+18,w/3-1,()->{page=14;rebuildWidgets();}).active=page!=14;
        for(int i=0;i<GROUP[page].length;i++){
            int index=GROUP[page][i], top=y+42+21*i;
            if(index==FILM)btn("Look   "+FILMS[values[FILM]]+"  >",x,top,w,()->{
                int[] next=values.clone();
                next[FILM]=(next[FILM]+1)%FILMS.length;
                values=next;compareOriginal=false;rebuildWidgets();
            });
            else addRenderableWidget(new Control(x,top,w-(hue(index)?18:0),index));
        }
        compareButton=btn(compareOriginal?"Show grade":"Show original",x,y+extra+172,w-53,()->{
            compareOriginal=!compareOriginal;rebuildWidgets();
        });
        btn("Reset",x+w-51,y+extra+172,51,()->{resetGrade();rebuildWidgets();});
        btn("Back",x,y+extra+195,w/2-1,()->{compareOriginal=false;page=10;rebuildWidgets();});
        btn("Done",x+w/2+1,y+extra+195,w/2-1,this::onClose);
    }
    public void extractBackground(GuiGraphicsExtractor g){
        if(page>=12){
            g.fill(x-5,y-4,x+w+5,y+extra+220,0xd809151c);
            g.fill(x-5,y-4,x+w+5,y-2,0xffffca88);
            if(page>=16){
                g.text(font,"FILM & LIGHT",x+1,y+5,0xffffd598);
                String state=compareLight?"Bypassed":"Active";
                g.text(font,state,x+w-font.width(state)-1,y+5,0xffafe7da);
                return;
            }
            if(page==15){
                g.text(font,"CLOUD LAYERS",x+1,y+4,0xffffd598);
                return;
            }
            g.text(font,"COLOR GRADING",x+1,y+4,0xffffd598);
            String name=compareOriginal?"Original":FILMS[values[FILM]];
            g.text(font,name,x+w-font.width(name)-1,y+4,0xffafe7da);
            if(page==13){
                for(int i=0;i<6;i+=2){
                    int top=y+44+21*i;
                    int rgb=java.awt.Color.HSBtoRGB(values[GROUP[page][i]]/360f,.78f,1f);
                    g.fill(x+w-16,top,x+w,top+16,rgb);
                }
            }
            return;
        }
        g.fill(x-6,y-4,x+w+4,y+extra+188,0xc80a151c);
        g.fill(x-6,y-4,x+w+4,y-2,0xffffca88);
        g.text(font,"S O L S T I C E",x+3,y+8,0xffffd598);
        g.text(font,"0.12",x+w-30,y+8,0xffafe7da);
        g.fill(x+1,y+extra+113,x+w-2,y+extra+114,0x68ffd598);
        g.centeredText(font,"Presets replace all sliders    /    Esc to save",width/2,y+extra+173,0xffb3d4d7);
    }
    private static String mapper(){return "Tone map   "+switch(values[23]){case 0 -> "SEUS";case 1 -> "ACES";default -> "Kappa";};}
    public boolean isPauseScreen(){return false;}
    public void removed(){compareOriginal=false;compareLight=false;save();}
    private final class Control extends AbstractSliderButton {
        final int index;
        Control(int x,int y,int w,int i){
            super(x,y,w,20,Component.empty(),(double)values[i]/max(i)); index=i;updateMessage();
        }
        protected void updateMessage(){int v=(int)Math.round(value*max(index));
            String unit=switch(index){
                case 54,56,57 -> (v>50?"+":"")+(v-50)*2+"%";
                case 58,60,62 -> v+"°";
                case 32 -> v==0?"Game":(1<<v)+"x";
                case 40 -> String.format(java.util.Locale.ROOT,"%.2f",2.+.04*v);
                case 49 -> v==0?"Instant":(v*2)+"s";
                case 105 -> String.format(java.util.Locale.ROOT,"%.2f px",1.+.02*v);
                case 47,88,92,93,94,95,96,97,98,99,101,102,103,104,106,107 -> v==0?"Off":v+"%";
                default -> v+"%";
            };
            setMessage(Component.literal(LABEL[index]+"  "+unit));
        }
        protected void applyValue(){
            int[] next=values.clone();next[index]=(int)Math.round(value*max(index));values=next;
            if(page>=16 && compareLight){
                compareLight=false;
                compareButton.setMessage(Component.literal("Bypass effects"));
            }
            if(page>=12 && page<=14 && compareOriginal){
                compareOriginal=false;
                compareButton.setMessage(Component.literal("Show original"));
            }
        }
    }
}
