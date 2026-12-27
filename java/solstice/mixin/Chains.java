package solstice.mixin;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.*;
import net.minecraft.client.renderer.*;
import solstice.*;
import com.google.gson.JsonParser;
import com.mojang.serialization.JsonOps;
import net.minecraft.resources.Identifier;
import java.util.*;
@Mixin(ShaderManager.class)
abstract class Chains {
    @ModifyArg(method="loadConfigs",at=@At(value="INVOKE",target="Lnet/minecraft/client/renderer/ShaderManager$Configs;<init>(Ljava/util/Map;Ljava/util/Map;Ljava/util/Map;)V"),index=2)
    private static Map<Identifier,PostChainConfig> solsticeChain(Map<Identifier,PostChainConfig> original){
        var copy=new HashMap<>(original);
        copy.put(Sources.ID,PostChainConfig.CODEC.parse(JsonOps.INSTANCE,JsonParser.parseString(Sources.read("chain.json"))).getOrThrow());
        return Map.copyOf(copy);
    }
}
