package solstice;
import net.fabricmc.loader.api.FabricLoader;
import java.nio.file.*;
import java.util.Properties;
import java.io.IOException;

public final class Look {
    public static final String[] LABEL={"Sunlight","Cast shadows","Ambient occlusion","Torch warmth",
        "Haze","Light shafts","Cloud cover","Cloud detail",
        "Wave height","Reflections","Water clarity","Caustics",
        "Exposure","Contrast","Saturation","Bloom",
        "Rain sheen","Ripples","Sky intensity","Shadow reach",
        "PCSS softness","Bounce light","Leaf scatter","Tone map",
        "Volume quality","Cloud depth","Mist patches","Sun scatter",
        "Refraction","Water fog","Diving rays","Swell",
        "Anisotropy","Land scatter","Light color","Light radius","Wave speed","Wind chop","Sun glitter","Caustic blur",
        "SEUS curve","Auto exposure","Vibrance","Clarity",
        "Vignette","Sun glare","Halation","Depth of field",
        "Puddles","Drying time","Shadow depth","Warmth",
        "Color look","Grade strength","Tint","Black fade","Greens","Blues",
        "Shadow hue","Shadow tint","Midtone hue","Midtone tint","Highlight hue","Highlight tint",
        "Auto grade","Sunset warmth","Night cooling","Rain cooling",
        "Fog height","Weather fog","Sky haze","Lamp mist",
        "Cloud shadows","Moon shafts","Valley fog","Night darkness",
        "Day warmth","Day contrast","Cloud height","Fog level",
        "Low clouds","Mid clouds","High clouds","Cloud speed",
        "Daylight AgX","Stars","Cloud contrast","Cloud shafts",
        "Motion blur","Clear shallows","Calm water","Rose dusk",
        "Soft focus","Diffusion","Film grain","Lens fringe",
        "Golden light","Distance mist","Sunlit dust","Canopy shade"};
    public static final String[] FILMS={"Neutral","Amber","Coast","Alpine","Dusk","Silver"};
    public static final int FILM=52, STRENGTH=53;
    public static volatile boolean compareOriginal, compareLight;
    public static final int LIGHT_START=92;
    public static final int[][] PRESETS={
        {100,98,65,75, 70,80,54,75, 85,100,78,27, 105,105,100,84, 90,75,100,90, 27,80,74,2, 80,84,66,80, 77,66,88,62, 4,68,85,80, 90,78,85,78, 35,68,54,49, 24,58,56,0, 88,60,74,72, 1,70,50,0,50,50, 200,0,32,0,44,0, 85,82,18,80, 49,72,70,68, 84,36,82,78, 70,65,48,42, 36,54,56,50, 86,76,80,83, 44,94,83,96, 68,65,21,19, 36,78,66,79},
        {100,90,40,75, 68,40,46,34, 72,90,78,21, 105,105,100,65, 70,55,100,48, 23,60,62,2, 45,54,45,56, 68,60,66,55, 3,60,77,70, 90,65,75,80, 35,68,49,43, 22,45,38,0, 77,50,65,65, 1,70,50,0,50,50, 200,0,32,0,44,0, 85,82,18,80, 49,72,70,68, 84,36,82,78, 70,65,48,42, 36,54,56,50, 86,76,80,83, 44,94,83,96, 58,55,18,14, 35,74,40,74},
        {95,77,0,65, 60,0,42,10, 55,50,80,0, 100,100,100,0, 45,35,95,20, 14,0,45,2, 0,0,0,0, 40,57,0,45, 2,42,61,60, 90,34,65,88, 35,59,45,26, 20,0,0,0, 60,35,54,60, 1,70,50,0,50,50, 200,0,32,0,44,0, 85,82,18,80, 49,72,70,68, 84,36,82,78, 70,65,48,42, 36,54,56,50, 86,76,80,83, 44,94,83,96, 48,35,12,0, 33,65,0,66}
    };
    public static final String[] NAMES={"Cinematic","Balanced","Light"};
    public static volatile int[] values=PRESETS[0].clone();
    public static volatile boolean enabled=true;
    public static volatile boolean water=true;
    private static final Path FILE=FabricLoader.getInstance().getConfigDir().resolve("solstice.properties");
    static {
        if(Files.isRegularFile(FILE)) try(var r=Files.newBufferedReader(FILE)){
            Properties p=new Properties();p.load(r);
            enabled=Boolean.parseBoolean(p.getProperty("enabled","true"));
            water=Boolean.parseBoolean(p.getProperty("water","true"));
            for(int i=0;i<values.length;i++) {
                String s=p.getProperty(LABEL[i],i==2?p.getProperty("Contact shade"):null);
                if(s!=null) values[i]=Math.clamp(Integer.parseInt(s),0,max(i));
            }
            // Older automatic grades had a considerably bluer moonlight preset.
            if(!p.containsKey("Stars") && (values[66]==42 || (!p.containsKey("Night darkness") && values[66]==71)))values[66]=PRESETS[0][66];
            // Migrate unchanged 0.2 preset values. Keep user-tuned sliders.
            if(!p.containsKey("Anisotropy")){
                if(values[11]==80)values[11]=27;
                else if(values[11]==40)values[11]=21;
                if(values[15]==60)values[15]=84;
                else if(values[15]==30)values[15]=65;
            }
            // New controls inherit the corresponding preset if its old shadow
            // pair is still intact. Never reset a customised pair.
            if(!p.containsKey("Shadow depth")){
                int[][] old={{85,72},{74,56},{55,25}};
                for(int i=0;i<old.length;i++){
                    if(values[1]!=old[i][0] || values[20]!=old[i][1])continue;
                    values[1]=PRESETS[i][1];
                    values[20]=PRESETS[i][20];
                    for(int j=48;j<FILM;j++)
                        if(!p.containsKey(LABEL[j]))values[j]=PRESETS[i][j];
                    break;
                }
            }
        } catch(Exception e){System.err.println("[Solstice] Invalid look: "+e);}
    }
    public static void resetGrade(){
        int[] next=values.clone();
        System.arraycopy(PRESETS[0],FILM,next,FILM,68-FILM);
        next[76]=PRESETS[0][76]; next[77]=PRESETS[0][77]; next[91]=PRESETS[0][91];
        values=next;
        compareOriginal=false;
    }
    public static boolean hue(int i){return i==58 || i==60 || i==62;}
    public static int max(int i){
        if(i==FILM)return FILMS.length-1;
        if(hue(i))return 360;
        return i==23?2:i==32?4:i==15||i==36||i==0||i==4||i==8||i==12||i==13||i==14||i==18?160:100;}
    public static void save(){
        Properties p=new Properties();
        p.setProperty("enabled",String.valueOf(enabled)); p.setProperty("water",String.valueOf(water));
        for(int i=0;i<values.length;i++) p.setProperty(LABEL[i],String.valueOf(values[i]));
        try{ Files.createDirectories(FILE.getParent());
            try(var w=Files.newBufferedWriter(FILE)){p.store(w,"Solstice | Press O in a world");}
        }catch(IOException e){System.err.println("[Solstice] Could not save settings: "+e);}
    }
}
