package mnchrome.phone;

import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import net.neoforged.fml.common.Mod;

/**
 * Gadgets and Gizmos bundles SQLite without its Android library, so a server on a phone crashes when it opens a database.
 * This unpacks the Android library of the same SQLite version and tells the SQLite driver where it is.
 */
@Mod("mnchrome_phone")
public class PhonePatch {
    public PhonePatch() {
        install();
    }

    public static void install() {
        if (!System.getProperty("os.name", "").contains("Linux") || !System.getProperty("os.arch", "").equals("aarch64")) return;
        if (System.getProperty("org.sqlite.lib.path") != null) return;
        try (InputStream in = PhonePatch.class.getResourceAsStream("/natives/libsqlitejdbc.so")) {
            Path dir = Files.createTempDirectory("mnchrome-sqlite");
            Path lib = dir.resolve("libsqlitejdbc.so");
            Files.copy(in, lib, StandardCopyOption.REPLACE_EXISTING);
            lib.toFile().deleteOnExit();
            dir.toFile().deleteOnExit();
            System.setProperty("org.sqlite.lib.path", dir.toAbsolutePath().toString());
            System.setProperty("org.sqlite.lib.name", "libsqlitejdbc.so");
            System.out.println("[MNCHROME] Android SQLite ready: " + lib.toAbsolutePath());
        } catch (Exception e) {
            System.out.println("[MNCHROME] Android SQLite could not be prepared: " + e);
        }
    }
}
