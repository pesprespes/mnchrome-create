package mnchrome.quietpacks;

import java.util.ArrayList;
import java.util.Collection;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/** Decides whether the selected resource packs are already the ones in use. */
public final class PackOrder {
    private PackOrder() {}

    /**
     * Packs that are selected but not visible to the player (fixed packs and the packs inside every mod) are ignored.
     *
     * @param loaded    ids of the packs the game is using now, in order
     * @param visible   ids of the selected packs that go to options.txt, in order
     * @param saved     ids that were in options.txt before
     * @param available ids of every pack that exists, hidden ones too
     * @param selected  ids of every selected pack, hidden ones too
     * @return the visible or switched off packs in use, in order; equal to visible when a reload would change nothing
     */
    public static List<String> inUse(List<String> loaded, List<String> visible, Collection<String> saved, Collection<String> available, Collection<String> selected) {
        Set<String> relevant = new HashSet<>(available);
        relevant.removeAll(new HashSet<>(selected));
        relevant.addAll(saved);
        relevant.addAll(visible);
        List<String> inUse = new ArrayList<>();
        for (String id : loaded) {
            if (relevant.contains(id)) inUse.add(id);
        }
        return inUse;
    }
}
