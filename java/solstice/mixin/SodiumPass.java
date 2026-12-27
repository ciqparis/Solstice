package solstice.mixin;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.renderpearl.api.buffers.GpuBufferSlice;
import com.mojang.renderpearl.api.commands.RenderPass;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;

@Pseudo
@Mixin(targets="net.caffeinemc.mods.sodium.client.render.chunk.DefaultChunkRenderer",remap=false)
abstract class SodiumPass {
    @Redirect(method="render",at=@At(value="INVOKE",target="Lcom/mojang/renderpearl/api/commands/RenderPass;setUniform(Ljava/lang/String;Lcom/mojang/renderpearl/api/buffers/GpuBufferSlice;)V",ordinal=0))
    private void solsticeBindings(RenderPass pass,String name,GpuBufferSlice src){
        pass.setUniform(name,src);
        pass.setUniform("Globals",RenderSystem.getGlobalSettingsUniform());
    }
}
