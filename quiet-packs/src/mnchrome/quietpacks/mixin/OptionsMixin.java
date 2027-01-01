package mnchrome.quietpacks.mixin;

import java.util.ArrayList;
import java.util.List;
import mnchrome.quietpacks.PackOrder;
import net.minecraft.client.Minecraft;
import net.minecraft.client.Options;
import net.minecraft.server.packs.PackResources;
import net.minecraft.server.packs.repository.PackRepository;
import org.slf4j.LoggerFactory;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Redirect;

/**
 * The game reloads when the selection differs from options.txt. Packs that mods switch on by themselves are not
 * in options.txt at startup, so just looking at the pack screen reloads everything. Compare with the packs in use instead.
 */
@Mixin(Options.class)
public abstract class OptionsMixin {
    @Redirect(method = "updateResourcePacks", at = @At(value = "INVOKE", target = "Ljava/util/List;equals(Ljava/lang/Object;)Z"))
    private boolean mnchrome$compareWithPacksInUse(List<String> now, Object before, PackRepository repository) {
        if (now.equals(before)) return true;
        List<String> saved = new ArrayList<>();
        for (Object id : (List<?>) before) saved.add((String) id);
        List<String> loaded = Minecraft.getInstance().getResourceManager().listPacks().map(PackResources::packId).toList();
        List<String> inUse = PackOrder.inUse(loaded, now, saved, repository.getAvailableIds(), repository.getSelectedIds());
        boolean same = inUse.equals(now);
        var log = LoggerFactory.getLogger("MNCHROME Quiet Packs");
        if (same) log.info("Resource packs did not change, reload skipped");
        else log.info("Resource packs changed, reloading. In use: {} Selected: {}", inUse, now);
        return same;
    }
}
