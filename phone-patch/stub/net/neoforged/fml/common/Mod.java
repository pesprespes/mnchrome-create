package net.neoforged.fml.common;

import java.lang.annotation.*;

/** Only for compiling, not packed: the real annotation comes from NeoForge. */
@Retention(RetentionPolicy.RUNTIME)
@Target(ElementType.TYPE)
public @interface Mod {
    String value();
}
