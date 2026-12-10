package app.astra.desktop.auth

import app.astra.desktop.Multi
import com.sun.jna.Platform
import com.sun.jna.platform.win32.Crypt32Util
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.nio.file.attribute.PosixFilePermissions
import java.util.Properties
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class Session(
    val accessToken: String,
    val refreshToken: String,
    val userId: String,
    val displayName: String,
)

class SessionStore {
    private val dir: File = run {
        val appData = System.getenv("APPDATA")
        val home = System.getProperty("user.home")
        val base = when {
            appData != null -> File(appData, "Astra")
            Platform.isLinux() -> {
                val dados = System.getenv("XDG_DATA_HOME")?.takeIf { it.isNotBlank() } ?: "$home/.local/share"
                File(dados, "astra")
            }
            else -> File(home, ".astra")
        }
        val slot = Multi.slot
        if (slot != null) File("${base.path}-teste$slot") else base
    }
    private val file = File(dir, "session.bin")
    private val legacyFile = File(dir, "session.properties")
    private val cofre: CofreDoSistema? =
        if (Platform.isLinux()) CofreDoSistema(Multi.slot?.let { "teste$it" } ?: "principal") else null

    private val lock = Any()

    @Volatile
    private var cache: Session? = null

    @Volatile
    private var loaded = false

    private val _vencida = MutableStateFlow(false)
    val vencida: StateFlow<Boolean> = _vencida.asStateFlow()

    fun load(): Session? {
        if (loaded) return cache
        synchronized(lock) {
            if (loaded) return cache
            migrateLegacy()
            cache = readDisk()
            loaded = true
            return cache
        }
    }

    fun save(s: Session) {
        synchronized(lock) {
            cache = s
            loaded = true
            _vencida.value = false
            runCatching {
                dir.mkdirs()
                val p = Properties()
                p.setProperty("accessToken", s.accessToken)
                p.setProperty("refreshToken", s.refreshToken)
                p.setProperty("userId", s.userId)
                p.setProperty("displayName", s.displayName)
                val out = ByteArrayOutputStream()
                p.store(out, "Astra session")
                val plain = out.toByteArray()
                if (cofre?.guardar(plain) == true) {
                    file.delete()
                    return@runCatching
                }
                val cipher = if (Platform.isWindows()) Crypt32Util.cryptProtectData(plain) else plain
                val tmp = File(dir, "session.bin.tmp")
                gravarSomenteParaODono(tmp, cipher)
                Files.move(
                    tmp.toPath(), file.toPath(),
                    StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE,
                )
            }
        }
    }

    fun clear() {
        synchronized(lock) {
            cache = null
            loaded = true
            cofre?.apagar()
            file.delete()
            legacyFile.delete()
        }
    }

    fun encerrarVencida() {
        synchronized(lock) {
            clear()
            _vencida.value = true
        }
    }

    private fun gravarSomenteParaODono(destino: File, bytes: ByteArray) {
        if (!Platform.isWindows()) {
            Files.deleteIfExists(destino.toPath())
            val soDoDono = PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rw-------"))
            Files.createFile(destino.toPath(), soDoDono)
        }
        destino.writeBytes(bytes)
    }

    private fun readDisk(): Session? {
        val doCofre = if (file.exists()) null else cofre?.ler()
        if (doCofre == null && !file.exists()) return null
        return runCatching {
            val raw = doCofre ?: file.readBytes()
            val plain = if (Platform.isWindows()) Crypt32Util.cryptUnprotectData(raw) else raw
            val p = Properties().apply { load(ByteArrayInputStream(plain)) }
            Session(
                accessToken = p.getProperty("accessToken") ?: return null,
                refreshToken = p.getProperty("refreshToken") ?: return null,
                userId = p.getProperty("userId") ?: return null,
                displayName = p.getProperty("displayName") ?: "",
            )
        }.getOrNull()
    }

    private fun migrateLegacy() {
        if (!legacyFile.exists()) return
        if (file.exists()) {
            legacyFile.delete()
            return
        }
        val s = runCatching {
            val p = Properties().apply { legacyFile.inputStream().use { load(it) } }
            Session(
                accessToken = p.getProperty("accessToken") ?: return,
                refreshToken = p.getProperty("refreshToken") ?: return,
                userId = p.getProperty("userId") ?: return,
                displayName = p.getProperty("displayName") ?: "",
            )
        }.getOrNull() ?: return
        save(s)
        if (file.exists()) legacyFile.delete()
    }

    private val uiFile = File(dir, "ui.properties")
    private val uiLock = Any()
    private val escritaLock = Any()
    private var uiProps: Properties? = null
    private val gravacaoPendente = AtomicBoolean(false)
    private val gravador = Executors.newSingleThreadExecutor { tarefa ->
        Thread(tarefa, "astra-ui-prefs").apply { isDaemon = true }
    }

    init {
        Runtime.getRuntime().addShutdownHook(Thread { gravarPendencias() })
    }

    private fun uiPropsLocked(): Properties {
        uiProps?.let { return it }
        val lidas = Properties()
        val leu = !uiFile.exists() || runCatching { uiFile.inputStream().use { lidas.load(it) } }.isSuccess
        if (leu) uiProps = lidas
        return lidas
    }

    fun uiPref(key: String): String? = synchronized(uiLock) { uiPropsLocked().getProperty(key) }

    fun setUiPref(key: String, value: String?) = setUiPrefs(mapOf(key to value))

    fun setUiPrefs(valores: Map<String, String?>) {
        if (valores.isEmpty()) return
        synchronized(uiLock) {
            val p = uiPropsLocked()
            valores.forEach { (key, value) -> if (value == null) p.remove(key) else p.setProperty(key, value) }
        }
        if (gravacaoPendente.compareAndSet(false, true)) gravador.execute { gravarUiPrefs() }
    }

    fun gravarPendencias() {
        if (gravacaoPendente.get()) gravarUiPrefs() else synchronized(escritaLock) { }
    }

    private fun gravarUiPrefs() {
        synchronized(escritaLock) {
            gravacaoPendente.set(false)
            val copia = synchronized(uiLock) { uiProps?.let { lidas -> Properties().apply { putAll(lidas) } } }
                ?: return
            runCatching {
                dir.mkdirs()
                val tmp = File(dir, "ui.properties.tmp")
                tmp.outputStream().use { copia.store(it, "Astra ui prefs") }
                Files.move(tmp.toPath(), uiFile.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
            }
        }
    }

    fun deviceId(): String = synchronized(lock) {
        uiPref("deviceId") ?: java.util.UUID.randomUUID().toString().also { setUiPref("deviceId", it) }
    }
}
