package solstice.mixin;
import net.minecraft.client.Minecraft;
import net.minecraft.data.AtlasIds;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.world.level.Level;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
import solstice.*;
@Mixin(Minecraft.class)
abstract class Survey {
    private int solsticeTicks;
    private ClientLevel solsticeWorld;
    @Inject(method="tick",at=@At("TAIL"))
    private void solsticeSurvey(CallbackInfo ci){
        Minecraft mc=(Minecraft)(Object)this;
        Mobile.capture(mc);
        if(mc.level!=solsticeWorld){
            solsticeWorld=mc.level;
            Field.wetness=Field.thunder=0;
            Field.skyAccess=1;
            solsticeTicks=0;
        }
        if(mc.level==null || mc.level.dimension()!=Level.OVERWORLD || mc.getCameraEntity()==null || mc.gui.overlay()!=null)return;
        if(!mc.isPaused()){
            float rain=mc.level.getRainLevel(1);
            Field.thunder=mc.level.getThunderLevel(1);
            var eye=net.minecraft.core.BlockPos.containing(mc.getCameraEntity().getEyePosition());
            float sky=mc.level.getBrightness(net.minecraft.world.level.LightLayer.SKY,eye)/15f;
            Field.skyAccess+=(sky-Field.skyAccess)*.14f;
            Field.wetness=WetGround.tick(Field.wetness,rain,Look.values[49]);
        }
        if(!Look.enabled)return;
        if((solsticeTicks++%4)==0){
            Field.sprites(mc.getAtlasManager().getAtlasOrThrow(AtlasIds.BLOCKS));
            Field.scan(mc.level,mc.getCameraEntity().blockPosition(),mc.gameRenderer.gameRenderState().levelRenderState.skyRenderState.sunAngle);
        }
    }
}
