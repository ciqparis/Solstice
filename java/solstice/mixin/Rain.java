package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.*;
import net.minecraft.client.renderer.*;
import solstice.*;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.renderer.state.level.WeatherRenderState;
import net.minecraft.world.level.Level;
import net.minecraft.world.phys.Vec3;
@Mixin(WeatherEffectRenderer.class)
abstract class Rain {
    @Inject(method="extractRenderState",at=@At("TAIL"))
    private void solsticeRain(ClientLevel level,float partial,Vec3 pos,WeatherRenderState weather,CallbackInfo ci){
        if(Look.enabled && level.dimension()==Level.OVERWORLD && !weather.rainColumns.isEmpty())weather.intensity*=
            net.minecraft.client.Minecraft.getInstance().gameRenderer.useImprovedTransparency()?.16f:.36f;
    }
}
