package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.*;
import net.minecraft.client.renderer.*;
import solstice.*;
import net.minecraft.world.level.dimension.DimensionType;
import net.minecraft.client.renderer.state.level.LevelRenderState;
@Mixin(LevelRenderer.class)
abstract class Clouds {
    @Shadow @Final private LevelRenderState levelRenderState;
    @Inject(method="shouldRenderClouds",at=@At("HEAD"),cancellable=true)
    private void solsticeClouds(CallbackInfoReturnable<Boolean> ci){
        if(Look.enabled && levelRenderState.skyRenderState.skybox==DimensionType.Skybox.OVERWORLD)ci.setReturnValue(false);
    }
}
