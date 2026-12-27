package solstice;

import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.world.level.block.Block;

/**
 * Compact local lights for a 64 KiB Globals buffer. Each 8-block cell lists
 * the four strongest nearby sources. World units are relative to the survey.
 */
final class Lamps {
    static final int GRID=700, COUNT=128, WORDS=GRID+COUNT*2;
    private final int[] positions=new int[COUNT];
    private final int[] colors=new int[COUNT];
    private final int[] priority=new int[COUNT];
    private int size,lowest;
    private static int tint(Block block){
        String id=BuiltInRegistries.BLOCK.getKey(block).getPath();
        if(id.contains("soul_"))return 0x24dbff;
        if(id.contains("redstone") && !id.contains("lamp"))return 0xff2411;
        if(id.contains("sea_lantern"))return 0x75ffe1;
        if(id.contains("portal") || id.contains("amethyst"))return 0xc366ff;
        if(id.contains("copper") || id.contains("verdant") || id.contains("sea_pickle"))return 0x66ff9e;
        if(id.contains("pearlescent") || id.contains("blossom"))return 0xff8bca;
        if(id.contains("end_rod") || id.contains("beacon"))return 0xb9caff;
        if(id.contains("lava") || id.contains("magma") || id.contains("fire"))return 0xff5414;
        if(id.contains("glowstone") || id.contains("ochre"))return 0xffc458;
        return 0xff9036;
    }
    void add(int x,int y,int z,int emission,Block block){
        int dist=(x-40)*(x-40)+y*y+(z-40)*(z-40);
        int score=emission*emission*4096/(dist+9);
        if(size==COUNT && score<=priority[lowest])return;
        int k=size<COUNT?size++:lowest;
        positions[k]=x|(z<<8)|((y+24)<<16)|(emission<<24);
        colors[k]=tint(block);
        priority[k]=score;
        if(size==COUNT){
            lowest=0;
            for(int i=1;i<COUNT;i++)if(priority[i]<priority[lowest])lowest=i;
        }
    }
    void bake(int[] out){
        if(size==0)return;
        float[] weights=new float[GRID*4];
        int[] best=new int[GRID*4];
        // Zero marks an empty slot. The last 256 words store position and RGB.
        for(int i=0;i<size;i++){
            int p=positions[i];
            out[GRID+2*i]=p;out[GRID+2*i+1]=colors[i];
            float x=(p&255)+.5f,y=((p>>16)&255)+.5f,z=((p>>8)&255)+.5f;
            int cx=(int)x/8,cy=(int)y/8,cz=(int)z/8;
            float power=(p>>>24)*(p>>>24);
            for(int v=Math.max(0,cy-2);v<=Math.min(6,cy+2);v++)
            for(int u=Math.max(0,cz-2);u<=Math.min(9,cz+2);u++)
            for(int w=Math.max(0,cx-2);w<=Math.min(9,cx+2);w++){
                float dx=x-(w*8+4),dy=y-(v*8+4),dz=z-(u*8+4);
                float r=dx*dx+dy*dy+dz*dz;
                if(r>310)continue;
                int first=(v*100+u*10+w)*4;
                float weight=power/(1+r);
                if(weight<=weights[first+3])continue;
                int k=first+3;
                while(k>first && weight>weights[k-1]){
                    best[k]=best[k-1];weights[k]=weights[k-1];k--;
                }
                best[k]=i+1;weights[k]=weight;
            }
        }
        for(int i=0;i<GRID;i++){
            int j=i*4;
            out[i]=best[j]|(best[j+1]<<8)|(best[j+2]<<16)|(best[j+3]<<24);
        }
    }
}
