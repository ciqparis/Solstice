package solstice.mixin;
import net.minecraft.client.multiplayer.ClientLevel;
import net.minecraft.client.particle.*;
import net.minecraft.core.particles.*;
import net.minecraft.util.RandomSource;
import net.minecraft.world.level.Level;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;
import solstice.Look;

/** Retain vanilla rain impacts at a smaller scale alongside surface rings. */
@Mixin(WaterDropParticle.Provider.class)
abstract class RainDrops {
    @Inject(method="createParticle(Lnet/minecraft/core/particles/SimpleParticleType;Lnet/minecraft/client/multiplayer/ClientLevel;DDDDDDLnet/minecraft/util/RandomSource;)Lnet/minecraft/client/particle/Particle;",at=@At("RETURN"))
    private void solsticeImpact(SimpleParticleType type,ClientLevel level,double x,double y,double z,
            double vx,double vy,double vz,RandomSource random,CallbackInfoReturnable<Particle> ci){
        if(!Look.enabled || type!=ParticleTypes.RAIN || level.dimension()!=Level.OVERWORLD)return;
        if(ci.getReturnValue() instanceof WaterDropParticle drop){
            drop.scale(.38f);
            drop.setColor(1f,1f,.68f);
        }
    }
}
