import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.security.MessageDigest;

/** Télécharge et vérifie le wrapper officiel uniquement s'il manque. */
public final class WrapperBootstrap {
  private static final String VERSION = "8.14.3";
  private static final URI JAR = URI.create(
      "https://services.gradle.org/distributions/gradle-" + VERSION + "-wrapper.jar");
  private static final URI CHECKSUM = URI.create(JAR + ".sha256");

  public static void main(String[] args) throws Exception {
    if (args.length != 1) throw new IllegalArgumentException("Chemin du JAR requis");
    Path target = Path.of(args[0]).toAbsolutePath().normalize();
    if (Files.isRegularFile(target) && Files.size(target) > 0) return;
    Files.createDirectories(target.getParent());

    HttpClient client = HttpClient.newBuilder()
        .followRedirects(HttpClient.Redirect.NORMAL)
        .build();
    String expected = text(client, CHECKSUM).trim().split("\\s+")[0].toLowerCase();
    if (!expected.matches("[0-9a-f]{64}")) {
      throw new IOException("Somme SHA-256 Gradle invalide");
    }
    byte[] bytes = bytes(client, JAR);
    String actual = hex(MessageDigest.getInstance("SHA-256").digest(bytes));
    if (!MessageDigest.isEqual(expected.getBytes(), actual.getBytes())) {
      throw new IOException("Le wrapper Gradle téléchargé ne correspond pas au SHA-256 officiel");
    }
    Path temp = Files.createTempFile(target.getParent(), "gradle-wrapper-", ".jar");
    try {
      Files.write(temp, bytes);
      Files.move(temp, target, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
    } finally {
      Files.deleteIfExists(temp);
    }
  }

  private static String text(HttpClient client, URI uri) throws Exception {
    return new String(bytes(client, uri), java.nio.charset.StandardCharsets.UTF_8);
  }

  private static byte[] bytes(HttpClient client, URI uri) throws Exception {
    HttpRequest request = HttpRequest.newBuilder(uri).GET().build();
    HttpResponse<byte[]> response = client.send(request, HttpResponse.BodyHandlers.ofByteArray());
    if (response.statusCode() / 100 != 2) {
      throw new IOException("Téléchargement Gradle impossible (HTTP " + response.statusCode() + ")");
    }
    return response.body();
  }

  private static String hex(byte[] bytes) {
    StringBuilder result = new StringBuilder(bytes.length * 2);
    for (byte value : bytes) result.append(String.format("%02x", value));
    return result.toString();
  }
}
