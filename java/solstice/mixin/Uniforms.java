package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.*;
import net.minecraft.client.renderer.*;
import solstice.*;
import com.mojang.blaze3d.buffers.Std140Builder;
import net.minecraft.client.Minecraft;
import net.minecraft.world.level.dimension.DimensionType;
import net.minecraft.world.level.material.FogType;
import org.joml.Matrix4f;
import java.nio.ByteBuffer;
@Mixin(GlobalSettingsUniform.class)
abstract class Uniforms {
    @Shadow @Final @Mutable public static int UBO_SIZE;
    @Inject(method="<clinit>",at=@At("TAIL"))
    private static void solsticeSize(CallbackInfo ci){
        int settings=Look.LABEL.length;
        if(settings%4!=0)throw new IllegalStateException("Solstice requires vec4 groups");
        UBO_SIZE+=16*(5+Field.RECTS+settings/4+12+5)+Field.BYTES;
        if(UBO_SIZE>65536)throw new IllegalStateException("Solstice global block exceeds 64 KiB");
    }
    @Unique private ByteBuffer solsticeStorage;
    @Unique private double solsticeCloudTime;
    @Unique private double solsticeLastTick=-1.;
    @Unique private float solsticeDrift(long tick,float fraction,int speed){
        double now=tick+(double)fraction;
        // Integrate speed so adjusting or freezing drift keeps each bank
        // in place. Re-anchor only when entering a different timeline.
        if(solsticeLastTick<0 || now<solsticeLastTick-2 || now>solsticeLastTick+600)
            solsticeCloudTime=(now%72000)*.05;
        else solsticeCloudTime+=(now-solsticeLastTick)*.001*speed;
        solsticeLastTick=now;
        return (float)solsticeCloudTime;
    }
    @Redirect(method="update",at=@At(value="INVOKE",target="Lcom/mojang/blaze3d/buffers/Std140Builder;onStack(Lorg/lwjgl/system/MemoryStack;I)Lcom/mojang/blaze3d/buffers/Std140Builder;"))
    private Std140Builder solsticeBuffer(org.lwjgl.system.MemoryStack stack,int size){
        if(solsticeStorage==null)solsticeStorage=ByteBuffer.allocateDirect(size).order(java.nio.ByteOrder.nativeOrder());
        return Std140Builder.intoBuffer(solsticeStorage.clear());
    }
    @Redirect(method="update",at=@At(value="INVOKE",target="Lcom/mojang/blaze3d/buffers/Std140Builder;get()Ljava/nio/ByteBuffer;"))
    private ByteBuffer solsticeData(Std140Builder b){
        var state=Minecraft.getInstance().gameRenderer.gameRenderState();
        var level=state.levelRenderState;
        var cam=level.cameraRenderState;
        var sky=level.skyRenderState;
        var field=Field.current;
        boolean on=state.shouldRenderLevel && Look.enabled && sky.skybox==DimensionType.Skybox.OVERWORLD
            && cam.fogType!=FogType.LAVA && cam.fogType!=FogType.POWDER_SNOW;
        b.putVec4(-(float)Math.sin(sky.sunAngle),(float)Math.cos(sky.sunAngle),sky.rainBrightness,on?1:0);
        b.putVec4(field.x(),field.z(),cam.fogType==FogType.WATER?1:0,Look.water?1:0);
        b.putVec4((level.gameTime%72000+level.worldPartialTicks)*0.05f,Field.wetness,on?cam.fogData.renderDistanceStart:0,on?cam.fogData.renderDistanceEnd:0);
        b.putVec4(field.sx(),field.sy(),field.y(),field.offset());
        for(float f:Field.atlas)b.putFloat(f);
        int[] controls=Look.values;
        boolean preview=Look.compareOriginal, bypass=Look.compareLight;
        for(int i=0;i<controls.length;i++){
            float v=preview && i==Look.STRENGTH ? 0f : controls[i]*.01f;
            if(bypass && i>=Look.LIGHT_START && i<100)v=0f;
            if(i==83)v=solsticeDrift(level.gameTime,level.worldPartialTicks,controls[i]);
            b.putFloat(v);
        }
        b.putVec4(Field.thunder,Field.skyAccess,on?cam.fogData.environmentalEnd:0,
                  on && cam.fogData.shouldCreateBossFog?1:0);
        Mobile.write(b,field,level.worldPartialTicks,on);
        Matrix4f vp=new Matrix4f();
        if(on)vp.set(cam.projectionMatrix).mul(cam.viewRotationMatrix);
        b.putMat4f(vp);b.putMat4f(vp.invert());b.putMat4f(new Matrix4f());
        for(int[] data:new int[][]{field.cells(),field.shadow(),field.emit(),field.lamps()})
        for(int i=0;i<data.length;i+=4)b.putIVec4(data[i],data[i+1],data[i+2],data[i+3]);
        return b.get();
    }
}
