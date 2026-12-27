package solstice.mixin;
import com.mojang.blaze3d.platform.InputConstants;
import net.minecraft.client.*;
import net.minecraft.client.input.KeyEvent;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
import solstice.LookScreen;
@Mixin(KeyboardHandler.class)
abstract class Keys {
    @Inject(method="keyPress",at=@At("HEAD"),cancellable=true)
    private void solsticeMenu(long window,int action,KeyEvent key,CallbackInfo ci){
        Minecraft mc=Minecraft.getInstance();
        if(action==InputConstants.PRESS && key.key()==InputConstants.KEY_O && !key.repeat() && key.modifiers()==0
                && mc.level!=null && mc.gui.screen()==null && mc.gui.overlay()==null){
            mc.gui.setScreen(new LookScreen());ci.cancel();
        }
    }
}
