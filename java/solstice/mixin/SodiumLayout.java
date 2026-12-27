package solstice.mixin;
import com.mojang.renderpearl.api.pipeline.*;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;

// The Sodium terrain program owns its own layout. Add Minecraft's dynamic
// Globals block next to the region uniforms for all terrain passes.
@Pseudo
@Mixin(targets="net.caffeinemc.mods.sodium.client.render.chunk.shader.SodiumTerrainPipelines",remap=false)
abstract class SodiumLayout {
    @Redirect(method="<clinit>",at=@At(value="INVOKE",ordinal=0,target="Lcom/mojang/renderpearl/api/pipeline/BindGroupLayout$Builder;build()Lcom/mojang/renderpearl/api/pipeline/BindGroupLayout;"))
    private static BindGroupLayout solsticeLayout(BindGroupLayout.Builder b){
        return b.withUniform("Globals",UniformType.UNIFORM_BUFFER).build();
    }
}
