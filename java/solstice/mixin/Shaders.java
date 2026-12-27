package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.*;
import net.minecraft.client.renderer.*;
import solstice.*;
import net.minecraft.resources.Identifier;
import com.mojang.renderpearl.api.pipeline.ShaderType;
@Mixin(targets="net.minecraft.client.renderer.ShaderManager$Configs")
abstract class Shaders {
    @Inject(method="getShader",at=@At("RETURN"),cancellable=true)
    private void solsticeSource(Identifier id,ShaderType type,CallbackInfoReturnable<String> ci){
        String original=ci.getReturnValue();
        String result=Sources.patch(id.toString(),type==ShaderType.VERTEX,original);
        if(original!=result)ci.setReturnValue(result);
    }
}
