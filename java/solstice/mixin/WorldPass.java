package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.*;
import net.minecraft.client.renderer.*;
import solstice.*;
import com.mojang.blaze3d.resource.CrossFrameResourcePool;
import com.mojang.blaze3d.systems.RenderSystem;
import org.joml.Matrix4f;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import net.minecraft.client.Minecraft;
import net.minecraft.world.level.dimension.DimensionType;
import com.mojang.blaze3d.pipeline.RenderTarget;
@Mixin(GameRenderer.class)
abstract class WorldPass {
    @Shadow @Final private CrossFrameResourcePool resourcePool;
    @Shadow @Final private RenderTarget mainRenderTarget;
    @Unique private final ByteBuffer solsticeView=ByteBuffer.allocateDirect(192).order(ByteOrder.nativeOrder());
    @Unique private final Matrix4f solsticeLastView=new Matrix4f();
    @Unique private net.minecraft.world.phys.Vec3 solsticeLastPos;
    @Unique private long solsticeLastFrame;
    @Unique private float solsticePitch,solsticeYaw;
    @Unique private int solsticeLevel;
    // Minecraft applies movement and hurt bobbing after it uploads Globals.
    // Patch just the three matrices before the first world draw.
    @ModifyArg(method="renderLevel",at=@At(value="INVOKE",target="Lnet/minecraft/client/renderer/ProjectionMatrixBuffer;getBuffer(Lorg/joml/Matrix4f;)Lcom/mojang/renderpearl/api/buffers/GpuBufferSlice;"),index=0)
    private Matrix4f solsticeBobbing(Matrix4f projection){
        var mc=Minecraft.getInstance();
        var state=mc.gameRenderer.gameRenderState().levelRenderState;
        var cam=state.cameraRenderState;
        if(!Look.enabled || state.skyRenderState.skybox!=DimensionType.Skybox.OVERWORLD){
            solsticeLastPos=null;
            return projection;
        }
        long now=System.nanoTime();
        int level=System.identityHashCode(mc.level);
        Matrix4f vp=new Matrix4f(projection).mul(cam.viewRotationMatrix);
        Matrix4f previous=new Matrix4f(vp);
        // Current coordinates are relative to the camera. Translate them
        // into the previous origin in double precision before projecting.
        if(solsticeLastPos!=null && solsticeLevel==level && now-solsticeLastFrame<180_000_000L
            && !mc.isPaused() && !cam.isPanoramicMode && mc.gui.screen()==null
            && Math.abs(Math.IEEEremainder(cam.yRot-solsticeYaw,360.))<32
            && Math.abs(cam.xRot-solsticePitch)<30 && cam.pos.distanceToSqr(solsticeLastPos)<36.){
            var delta=cam.pos.subtract(solsticeLastPos);
            previous.set(solsticeLastView).translate((float)delta.x,(float)delta.y,(float)delta.z);
        }
        solsticeLastView.set(vp);
        solsticeLastPos=mc.gui.screen()==null && !mc.isPaused() && !cam.isPanoramicMode?cam.pos:null;
        solsticePitch=cam.xRot;solsticeYaw=cam.yRot;
        solsticeLevel=level;solsticeLastFrame=now;
        solsticeView.clear();
        vp.get(0,solsticeView);vp.invert().get(64,solsticeView);
        previous.get(128,solsticeView);
        long offset=GlobalSettingsUniform.UBO_SIZE-Field.BYTES-192;
        RenderSystem.getDevice().createCommandEncoder().writeToBuffer(
            RenderSystem.getGlobalSettingsUniform().slice(offset,192),solsticeView);
        return projection;
    }
    @Inject(method="renderLevel",at=@At(value="INVOKE",target="Lnet/minecraft/client/renderer/LevelRenderer;render(Lcom/mojang/blaze3d/resource/GraphicsResourceAllocator;ZLnet/minecraft/client/renderer/state/level/CameraRenderState;Lcom/mojang/renderpearl/api/buffers/GpuBufferSlice;Z)V",shift=At.Shift.AFTER))
    private void solsticePass(CallbackInfo ci){
        var mc=Minecraft.getInstance();
        if(!Look.enabled || mc.gameRenderer.gameRenderState().levelRenderState.skyRenderState.skybox!=DimensionType.Skybox.OVERWORLD)return;
        var chain=mc.getShaderManager().getPostChain(Sources.ID,LevelTargetBundle.MAIN_TARGETS);
        if(chain!=null) chain.process(mainRenderTarget,resourcePool);
    }
}
