package solstice;

import com.mojang.blaze3d.buffers.Std140Builder;
import net.minecraft.client.Minecraft;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.world.entity.EntityTypes;
import net.minecraft.world.entity.HumanoidArm;
import net.minecraft.world.item.BlockItem;
import net.minecraft.world.item.ItemStack;
import net.minecraft.world.item.Items;
import net.minecraft.world.phys.Vec3;

/** Five vec4s shared by a local articulated shadow and three moving lights.
 * Read entities only at tick time. No render-side traversal of the level. */
public final class Mobile {
    private Mobile() {}
    private record Drop(Vec3 from, Vec3 to, int color, double dist2) {}
    private record Pose(Vec3 from, Vec3 to, float height, float yaw0, float yaw1,
                        float phase0, float phase1, float speed0, float speed1,
                        int left, int right, Drop[] drops) {}
    private static volatile Pose pose;
    private static int glow(ItemStack stack) {
        if(stack.isEmpty())return 0;
        var item=stack.getItem();
        if(item==Items.LAVA_BUCKET)return 0xff691f;
        if(item==Items.BLAZE_ROD || item==Items.BLAZE_POWDER)return 0xce7021;
        if(item==Items.GLOW_BERRIES || item==Items.GLOWSTONE_DUST)return 0xad7e3b;
        if(item==Items.GLOW_INK_SAC)return 0x287a7d;
        if(!(item instanceof BlockItem block))return 0;
        int intensity=block.getBlock().defaultBlockState().getLightEmission();
        if(intensity<=0)return 0;
        String id=BuiltInRegistries.BLOCK.getKey(block.getBlock()).getPath();
        int rgb=id.contains("soul_")?0x36deff:id.contains("redstone")?0xff351f:
                id.contains("sea_lantern")?0x86fff2:id.contains("amethyst")?0xc477ff:
                id.contains("copper")||id.contains("verdant")?0x60ffab:
                id.contains("end_rod")||id.contains("beacon")?0xceddff:
                id.contains("glowstone")?0xffcb76:0xff9d49;
        // A 24-bit RGB triplet is exactly representable in a float.
        return (((rgb>>16)*intensity/15)<<16) | ((((rgb>>8)&255)*intensity/15)<<8)
                | ((rgb&255)*intensity/15);
    }
    public static void capture(Minecraft mc) {
        var p=mc.player;
        if(!Look.enabled || p==null || mc.level==null || !p.isAlive()){
            pose=null;
            return;
        }
        boolean visible=!p.isSpectator() && !p.isInvisible() && !p.isSleeping()
            && !p.isSwimming() && !p.isFallFlying();
        int left=p.isSpectator()?0:glow(p.getItemHeldByArm(HumanoidArm.LEFT));
        int right=p.isSpectator()?0:glow(p.getItemHeldByArm(HumanoidArm.RIGHT));
        int count=3-(left!=0?1:0)-(right!=0?1:0);
        Drop[] drops=new Drop[count];
        Vec3 feet=p.getPosition(1f);
        for(var item:mc.level.getEntities(EntityTypes.ITEM,p.getBoundingBox().inflate(13.),
                e->e.isAlive() && !e.isInvisible())){
            double d=item.position().distanceToSqr(feet);
            if(d>=169. || drops[count-1]!=null && d>=drops[count-1].dist2)continue;
            int rgb=glow(item.getItem());
            if(rgb==0)continue;
            int slot=count-1;
            while(slot>0 && (drops[slot-1]==null || drops[slot-1].dist2>d)){
                drops[slot]=drops[slot-1];slot--;
            }
            drops[slot]=new Drop(item.getPosition(0f),item.getPosition(1f),rgb,d);
        }
        var walk=p.walkAnimation;
        pose=new Pose(p.getPosition(0f),feet,visible?p.getBbHeight():0,
            p.yBodyRotO,p.yBodyRot,walk.position(0f),walk.position(1f),
            walk.speed(0f),walk.speed(1f),left,right,drops);
    }
    public static void write(Std140Builder b,Field field,float t,boolean on) {
        Pose p=pose;
        if(!on || p==null){
            for(int i=0;i<5;i++)b.putVec4(0,0,0,0);
            return;
        }
        t=Math.clamp(t,0f,1f);
        Vec3 pos=p.from.lerp(p.to,t);
        float x=(float)(pos.x-field.x()),y=(float)pos.y,z=(float)(pos.z-field.z());
        double yaw=Math.toRadians(p.yaw0+t*Math.IEEEremainder(p.yaw1-p.yaw0,360.));
        float cos=(float)Math.cos(yaw),sin=(float)Math.sin(yaw);
        float speed=p.speed0+(p.speed1-p.speed0)*t;
        float swing=(float)Math.cos((p.phase0+(p.phase1-p.phase0)*t)*.6662)*Math.min(1,speed);
        b.putVec4(x,y,z,p.height);
        b.putVec4(cos,sin,swing,(p.left!=0?1:0)+(p.right!=0?2:0));
        float h=y+(p.height>0?p.height*.72f:1.24f);
        if(p.left!=0)b.putVec4(x+.34f*cos-.28f*sin,h,z+.34f*sin+.28f*cos,p.left);
        if(p.right!=0)b.putVec4(x-.34f*cos-.28f*sin,h,z-.34f*sin+.28f*cos,p.right);
        for(Drop drop:p.drops){
            if(drop==null){b.putVec4(0,0,0,0);continue;}
            Vec3 q=drop.from.lerp(drop.to,t);
            b.putVec4((float)(q.x-field.x()),(float)q.y+.30f,(float)(q.z-field.z()),drop.color);
        }
    }
}
