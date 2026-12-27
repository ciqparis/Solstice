package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
import com.mojang.blaze3d.systems.RenderSystem;
import net.minecraft.client.renderer.LevelRenderer;
import net.minecraft.client.renderer.state.level.LevelRenderState;
import net.minecraft.world.level.dimension.DimensionType;
import solstice.Look;

@Mixin(LevelRenderer.class)
abstract class Filtering {
    @Shadow @Final private LevelRenderState levelRenderState;
    @Unique private int solsticeFilter;
    @Inject(method="lambda$addMainPass$0",at=@At("HEAD"))
    private void solsticeRefresh(CallbackInfo ci){
        int bits=Look.enabled && levelRenderState.skyRenderState.skybox==DimensionType.Skybox.OVERWORLD ? Look.values[32] : 0;
        if(bits!=solsticeFilter){
            levelRenderState.shouldResetChunkLayerSampler=true;
            solsticeFilter=bits;
        }
    }
    @ModifyArg(method="lambda$addMainPass$0",at=@At(value="INVOKE",target="Lcom/mojang/renderpearl/api/device/GpuDevice;createSampler(Lcom/mojang/renderpearl/api/textures/AddressMode;Lcom/mojang/renderpearl/api/textures/AddressMode;Lcom/mojang/renderpearl/api/textures/FilterMode;Lcom/mojang/renderpearl/api/textures/FilterMode;ILjava/util/OptionalDouble;)Lcom/mojang/renderpearl/api/textures/GpuSampler;"),index=4)
    private int solsticeFilter(int original){
        int af=solsticeFilter==0?original:Math.max(1,Math.min(1<<solsticeFilter,RenderSystem.getDevice().getDeviceInfo().limits().maxAnisotropy()));
        System.out.println("[Solstice] Terrain sampler anisotropy "+af+"x");
        return af;
    }
}
