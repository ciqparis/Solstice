package solstice;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.core.BlockPos;
import net.minecraft.world.level.biome.Biome;
import net.minecraft.world.level.block.Blocks;
import net.minecraft.tags.*;
import net.minecraft.world.level.chunk.status.ChunkStatus;
import net.minecraft.world.level.levelgen.Heightmap;
import net.minecraft.client.renderer.texture.*;
import net.minecraft.resources.Identifier;

/** Immutable snapshot of loaded terrain only. The client never requests new chunks. */
public record Field(int x,int y,int z,float sx,float sy,float offset,int[] cells,int[] shadow,int[] emit,int[] lamps) {
    public static final int SIZE=80, WIDTH=192, LIGHTS=1024, RECTS=27;
    public static final int BYTES=4*(SIZE*SIZE+SIZE*WIDTH/2+LIGHTS+Lamps.WORDS);
    public static volatile float wetness, thunder, skyAccess=1f;
    public static volatile Field current=new Field(0,0,0,0,1,0,new int[SIZE*SIZE],new int[SIZE*WIDTH/2],new int[LIGHTS],new int[Lamps.WORDS]);
    public static volatile float[] atlas=new float[RECTS*4];
    private static final String[] SPRITES={"water_still","water_flow","water_overlay",
        "oak_leaves","spruce_leaves","birch_leaves","jungle_leaves","acacia_leaves","dark_oak_leaves",
        "cherry_leaves","azalea_leaves","flowering_azalea_leaves","mangrove_leaves","pale_oak_leaves",
        "short_grass","tall_grass_top","tall_grass_bottom","fern","large_fern_top","large_fern_bottom",
        "vine","lily_pad","sugar_cane","bamboo_large_leaves","bamboo_small_leaves","seagrass","kelp"};
    public static void sprites(TextureAtlas tex){
        float[] bounds=new float[RECTS*4];
        for(int i=0;i<SPRITES.length;i++){
            var sprite=tex.getSprite(Identifier.withDefaultNamespace("block/"+SPRITES[i]));
            if(sprite==null || sprite==tex.missingSprite())continue;
            int k=i*4;
            bounds[k]=sprite.getU0();bounds[k+1]=sprite.getV0();bounds[k+2]=sprite.getU1();bounds[k+3]=sprite.getV1();
        }
        atlas=bounds;
    }
    // Orthographic raster of unit voxels in the plane of the sun's path.
    // The Z axis stays aligned to block boundaries. Intersection with the
    // top and sunward side gives a depth at each sample, including overhangs.
    private void cast(int ix,int iy,int iz,boolean leaf){
        float xx=ix-39.5f, yy=iy+.5f;
        float u=sy*xx-sx*yy+offset, d=sx*xx+sy*yy;
        float extent=(sy+Math.abs(sx))*.5f;
        int first=Math.max(0,(int)Math.ceil((u-extent)*3+95.5));
        int last=Math.min(191,(int)Math.floor((u+extent)*3+95.5));
        for(int i=first;i<=last;i++){
            float du=(i-95.5f)/3-u;
            float side=(.5f-Math.copySign(1f,sx)*sy*du)/Math.max(Math.abs(sx),1e-6f);
            float top=(.5f+sx*du)/Math.max(sy,1e-6f);
            int dep=Math.round((64+d+Math.min(side,top))*256);
            int k=iz*WIDTH+i, shift=(k&1)*16;
            int old=shadow[k>>1];
            if(((old>>>shift)&32767)<dep)
                shadow[k>>1]=(old & ~(65535<<shift))|((dep|(leaf?32768:0))<<shift);
        }
    }
    private void emitter(int ix,int iy,int iz,int intensity){
        int key=ix|iz<<7|(iy+32)<<14;
        int slot=(key*0x9e3779b9)>>>22;
        for(int i=0;i<4;i++){
            int t=(slot+i)&1023;
            if(emit[t]==0){emit[t]=key|(intensity<<24);break;}
        }
    }
    public static void scan(ClientLevel level,BlockPos camera,float angle){
        int x0=camera.getX()-40,z0=camera.getZ()-40,y0=camera.getY();
        float sx=-(float)Math.sin(angle),sy=(float)Math.cos(angle);
        // Reuse the local caster atlas for the moon after sunset.
        if(sy<0){sx=-sx;sy=-sy;}
        double alignment=((double)sy*camera.getX()-(double)sx*y0)*3;
        float off=(float)((alignment-Math.rint(alignment))/3.);
        Field f=new Field(x0,y0,z0,sx,sy,off,new int[SIZE*SIZE],new int[SIZE*WIDTH/2],new int[LIGHTS],new int[Lamps.WORDS]);
        BlockPos.MutableBlockPos pos=new BlockPos.MutableBlockPos();
        var cache=level.getChunkSource();
        Lamps lamps=new Lamps();
        boolean wet=wetness>0;
        for(int z=z0;z<z0+SIZE;z++){
            for(int x=x0;x<x0+SIZE;){
                int end=Math.min((x|15)+1,x0+SIZE);
                var chunk=cache.getChunk(x>>4,z>>4,ChunkStatus.FULL,false);
                if(chunk==null){x=end;continue;}
                for(;x<end;x++){
                    int y=chunk.getHeight(Heightmap.Types.MOTION_BLOCKING,x&15,z&15);
                    var block=chunk.getBlockState(pos.set(x,y,z));
                    int rgb=block.getMapColor(level,pos).col;
                    int packed=(y+128)&1023 | (rgb>>19 &31)<<10 | (rgb>>11 &31)<<15 | (rgb>>3 &31)<<20;
                    if(block.getFluidState().is(FluidTags.WATER)){
                        int d=1;
                        while(d<24 && chunk.getBlockState(pos.set(x,y-d,z)).getFluidState().is(FluidTags.WATER))d++;
                        // Bits 25..29 hold depth. The last two bits describe
                        // the exposed ground and never contribute to depth.
                        packed|=d<<25;
                        if(wet && level.getPrecipitationAt(pos.set(x,y+1,z))==Biome.Precipitation.RAIN)
                            packed|=1<<30;
                    }else if(wet && block.getFluidState().isEmpty() && !block.is(BlockTags.LEAVES)
                            && !block.is(BlockTags.SNOW) && !block.is(BlockTags.ICE)
                            && !block.is(BlockTags.WOOL) && block.getLightEmission()==0){
                        boolean path=block.is(Blocks.DIRT_PATH);
                        if((path || (block.isSolidRender() && block.isCollisionShapeFullBlock(level,pos)))
                                && level.getPrecipitationAt(pos.set(x,y+1,z))==Biome.Precipitation.RAIN){
                            boolean porous=block.is(BlockTags.DIRT) || block.is(BlockTags.SAND) || block.is(Blocks.GRAVEL);
                            packed|=(path?3:porous?1:2)<<30;
                        }
                    }
                    f.cells[(z-z0)*SIZE+x-x0]=packed;
                    int limit=Math.min(y0+31,y+3);
                    boolean solidAbove=false;
                    for(int h=limit;h>=y0-24;h--){
                        var b=chunk.getBlockState(pos.set(x,h,z));
                        if(b.isAir()){solidAbove=false;continue;}
                        if(b.getLightEmission()>0){
                            f.emitter(x-x0,h-y0,z-z0,b.getLightEmission());
                            if(Look.values[34]>0)lamps.add(x-x0,h-y0,z-z0,b.getLightEmission(),b.getBlock());
                        }
                        boolean solid=b.isSolidRender();
                        if(sy>.006f && (solid || b.is(BlockTags.LEAVES))){
                            if(!solidAbove || !solid || Math.abs(sx)>.12f) f.cast(x-x0,h-y0,z-z0,!solid);
                        }
                        solidAbove=solid;
                    }
                }
            }
        }
        lamps.bake(f.lamps());
        current=f;
    }
}
