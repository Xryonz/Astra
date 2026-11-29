package app.astra.desktop.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.IntState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asComposeImageBitmap
import androidx.compose.ui.graphics.asSkiaBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import app.astra.desktop.net.ClienteCompartilhado
import app.astra.shared.AstraShared
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.unit.dp
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.ui.theme.Text
import app.astra.desktop.ui.theme.Tipo
import coil3.PlatformContext
import coil3.SingletonImageLoader
import coil3.compose.AsyncImage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.jetbrains.skia.Bitmap
import org.jetbrains.skia.Codec
import org.jetbrains.skia.Data
import org.jetbrains.skia.Image as SkiaImage
import org.koin.core.context.GlobalContext
import org.koin.core.qualifier.named
import java.util.Base64
import kotlin.math.roundToInt

internal class AnimatedFrames(
    val frames: List<ImageBitmap>,
    val durationsMs: List<Int>,
    val width: Int,
    val height: Int,
) {
    val bytes: Long get() = width.toLong() * height * 4 * frames.size

    private var emUso = 0
    private var descartada = false
    private var fechada = false

    @Synchronized
    fun usar() {
        emUso++
    }

    @Synchronized
    fun soltar() {
        emUso--
        if (emUso == 0 && descartada) fechar()
    }

    @Synchronized
    fun descartar() {
        descartada = true
        if (emUso == 0) fechar()
    }

    private fun fechar() {
        if (fechada) return
        fechada = true
        frames.forEach { runCatching { it.asSkiaBitmap().close() } }
    }
}

@Composable
fun AstraImage(
    url: String?,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    alignment: Alignment = Alignment.Center,
    blurhash: String? = null,
    proporcaoBlur: Float = 1.5f,
    tocar: Boolean = true,
    aoDescobrirQueAnima: () -> Unit = {},
    avisarSeGrandeDemais: Boolean = false,
) {
    val reduce = LocalReduceMotion.current
    var anim by remember(url) { mutableStateOf(url?.let { AnimatedImageStore.cached(it) }) }

    LaunchedEffect(url) {
        if (anim != null || url.isNullOrBlank()) return@LaunchedEffect
        if (!mightAnimate(url) || AnimatedImageStore.isKnownStatic(url)) return@LaunchedEffect
        val frames = withContext(Dispatchers.IO) { AnimatedImageStore.loadOrDecode(url) }
        if (frames != null) anim = frames
    }

    val a = anim
    if (a != null && a.frames.isNotEmpty()) {
        if (a.frames.size > 1) LaunchedEffect(a) { aoDescobrirQueAnima() }
        QuadrosAnimados(a, tocar = tocar && !reduce, marcarParado = !tocar && !reduce, contentDescription, modifier, alignment, contentScale)
    } else {
        val borrao by lembrarBlurhash(blurhash, proporcaoBlur)
        val comBorrao = modifier.drawBehind {
            val b = borrao ?: return@drawBehind
            drawImage(
                image = b,
                srcOffset = IntOffset.Zero,
                srcSize = IntSize(b.width, b.height),
                dstOffset = IntOffset.Zero,
                dstSize = IntSize(size.width.roundToInt(), size.height.roundToInt()),
            )
        }
        var falha by remember(url, rodadaDasImagens) { mutableStateOf<Throwable?>(null) }
        if (falha != null) {
            Box(
                if (contentDescription == null) comBorrao
                else comBorrao.semantics { this.contentDescription = contentDescription },
                contentAlignment = Alignment.Center,
            ) {
                if (avisarSeGrandeDemais && falha is ImagemGrandeDemais) AvisoDeImagemGrande()
            }
        } else {
            AsyncImage(
                model = url,
                contentDescription = contentDescription,
                modifier = comBorrao,
                alignment = alignment,
                contentScale = contentScale,
                onError = { falha = it.result.throwable },
            )
        }
    }
}

@Composable
private fun AvisoDeImagemGrande() {
    Text(
        "Imagem grande demais para abrir.",
        modifier = Modifier.padding(8.dp),
        style = Tipo.apoio.copy(textAlign = TextAlign.Center),
    )
}

@Composable
private fun QuadrosAnimados(
    a: AnimatedFrames,
    tocar: Boolean,
    marcarParado: Boolean,
    contentDescription: String?,
    modifier: Modifier,
    alignment: Alignment,
    contentScale: ContentScale,
) {
    DisposableEffect(a) {
        a.usar()
        onDispose { a.soltar() }
    }
    val indice = remember(a) { mutableIntStateOf(0) }
    if (tocar && a.frames.size > 1) {
        LaunchedEffect(a) {
            var i = 0
            var prazo = System.nanoTime()
            while (true) {
                prazo += a.durationsMs[i].coerceAtLeast(20) * NS_POR_MS
                val agora = System.nanoTime()
                if (agora - prazo > ATRASO_MAXIMO_NS) prazo = agora
                delay((prazo - agora).coerceAtLeast(0) / NS_POR_MS)
                i = (i + 1) % a.frames.size
                indice.intValue = i
            }
        }
    }
    Image(
        painter = remember(a) { QuadrosPainter(a.frames, indice) },
        contentDescription = contentDescription,
        modifier = modifier.then(
            if (marcarParado && a.frames.size > 1) Modifier.drawWithContent { drawContent(); desenharMarcaDeTocar() }
            else Modifier,
        ),
        alignment = alignment,
        contentScale = contentScale,
    )
}

private val RAIO_DA_MARCA = 13.dp
private val MARGEM_DA_MARCA = 8.dp

private fun DrawScope.desenharMarcaDeTocar() {
    val raio = minOf(RAIO_DA_MARCA.toPx(), size.minDimension / 4f)
    val margem = minOf(MARGEM_DA_MARCA.toPx(), size.minDimension / 8f)
    val centro = Offset(margem + raio, size.height - margem - raio)
    drawCircle(Obsidian.void.copy(alpha = 0.72f), raio, centro)
    val lado = raio * 0.9f
    val triangulo = Path().apply {
        moveTo(centro.x - lado * 0.35f, centro.y - lado * 0.5f)
        lineTo(centro.x + lado * 0.55f, centro.y)
        lineTo(centro.x - lado * 0.35f, centro.y + lado * 0.5f)
        close()
    }
    drawPath(triangulo, Obsidian.text1)
}

@Composable
internal fun lembrarQuadrosDaFoto(url: String, ladoPx: Int): AnimatedFrames? {
    var quadros by remember(url, ladoPx) {
        mutableStateOf(AnimatedImageStore.cached(url, ladoPx, cobrir = true))
    }
    LaunchedEffect(url, ladoPx) {
        if (quadros != null) return@LaunchedEffect
        delay(ESPERA_ANTES_DE_DECODIFICAR_MS)
        quadros = withContext(Dispatchers.IO) { AnimatedImageStore.loadOrDecode(url, ladoPx, cobrir = true) }
    }
    return quadros?.takeIf { it.frames.isNotEmpty() }
}

@Composable
internal fun FotoAnimada(quadros: AnimatedFrames, contentDescription: String?, modifier: Modifier) {
    QuadrosAnimados(quadros, tocar = true, marcarParado = false, contentDescription, modifier, Alignment.Center, ContentScale.Crop)
}

internal fun fotoSabidamenteParada(url: String): Boolean = AnimatedImageStore.isKnownStatic(url)

private const val ESPERA_ANTES_DE_DECODIFICAR_MS = 150L

private const val NS_POR_MS = 1_000_000L

private const val ATRASO_MAXIMO_NS = 1_000_000_000L

private class QuadrosPainter(
    private val quadros: List<ImageBitmap>,
    private val indice: IntState,
) : Painter() {
    override val intrinsicSize: Size =
        if (quadros.isEmpty()) Size.Unspecified
        else Size(quadros[0].width.toFloat(), quadros[0].height.toFloat())

    override fun DrawScope.onDraw() {
        if (quadros.isEmpty() || size.width <= 0f || size.height <= 0f) return
        val bmp = quadros[indice.intValue.coerceIn(0, quadros.lastIndex)]
        drawImage(
            image = bmp,
            srcOffset = IntOffset.Zero,
            srcSize = IntSize(bmp.width, bmp.height),
            dstOffset = IntOffset.Zero,
            dstSize = IntSize(size.width.roundToInt(), size.height.roundToInt()),
        )
    }
}

internal fun mightAnimate(url: String): Boolean {
    if (url.startsWith("data:")) {
        val head = url.substringBefore(',').lowercase()
        return "image/gif" in head || "image/webp" in head
    }
    val path = url.substringBefore('?').substringBefore('#').lowercase()
    return path.endsWith(".gif") || path.endsWith(".webp")
}

private const val ANIM_MAX_DIM = 1024

private fun decodeAnimated(
    bytes: ByteArray,
    lado: Int,
    cobrir: Boolean,
    ativo: () -> Boolean,
): AnimatedFrames? = runCatching {
    Data.makeFromBytes(bytes).use { dados ->
        Codec.makeFromData(dados).use { codec ->
            val info = codec.imageInfo
            if (cabeNaMemoria(info.width, info.height)) quadrosDoCodec(codec, lado, cobrir, ativo) else null
        }
    }
}.getOrElse { if (it is CancellationException) throw it else null }

private fun quadrosDoCodec(codec: Codec, lado: Int, cobrir: Boolean, ativo: () -> Boolean): AnimatedFrames? {
    val count = codec.frameCount
    if (count <= 1) return null
    val info = codec.imageInfo
    val w = info.width
    val h = info.height
    if (w <= 0 || h <= 0) return null
    val ladoDeReferencia = if (cobrir) minOf(w, h) else maxOf(w, h)
    val scale = minOf(1f, lado.toFloat() / ladoDeReferencia)
    val tw = (w * scale).toInt().coerceAtLeast(1)
    val th = (h * scale).toInt().coerceAtLeast(1)
    val perFrame = tw.toLong() * th * 4
    val maxFrames = (48L * 1024 * 1024 / perFrame).toInt()
    if (maxFrames < 2) return null
    val n = minOf(count, maxFrames)
    val fi = codec.framesInfo
    val bmp = Bitmap().apply { allocPixels(info) }
    val out = ArrayList<ImageBitmap>(n)
    val durs = ArrayList<Int>(n)
    try {
        for (i in 0 until n) {
            if (!ativo()) throw CancellationException()
            codec.readPixels(bmp, i)
            val full = SkiaImage.makeFromBitmap(bmp)
            try {
                out += if (scale < 1f) {
                    reduzirComMipmaps(full, tw, th).asComposeImageBitmap()
                } else {
                    full.toComposeImageBitmap()
                }
            } finally {
                runCatching { full.close() }
            }
            val d = fi.getOrNull(i)?.duration ?: 100
            durs += if (d <= 0) 100 else d
        }
    } catch (e: Throwable) {
        out.forEach { runCatching { it.asSkiaBitmap().close() } }
        throw e
    } finally {
        runCatching { bmp.close() }
    }
    return AnimatedFrames(out, durs, tw, th)
}

private const val ANIM_CACHE_BYTES = 48L * 1024 * 1024

private const val CARENCIA_DO_DESCARTE_MS = 5_000L

private object AnimatedImageStore {
    private val lock = Any()

    private data class Chave(val url: String, val lado: Int, val cobrir: Boolean)

    private val cache = LinkedHashMap<Chave, AnimatedFrames>(16, 0.75f, true)
    private var cacheBytes = 0L

    private fun trimLocked() {
        if (cacheBytes <= ANIM_CACHE_BYTES) return
        val it = cache.entries.iterator()
        while (it.hasNext() && cacheBytes > ANIM_CACHE_BYTES) {
            val saindo = it.next().value
            cacheBytes -= saindo.bytes
            it.remove()
            descartarDepois(saindo)
        }
    }
    private val staticKeys = object : LinkedHashMap<String, Boolean>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Boolean>) = size > 512
    }

    private val http by lazy { GlobalContext.get().get<OkHttpClient>(named("authed")) }

    private val descarte = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    private fun descartarDepois(quadros: AnimatedFrames) {
        descarte.launch {
            delay(CARENCIA_DO_DESCARTE_MS)
            quadros.descartar()
        }
    }

    private fun guardavel(chave: Chave) = !(chave.cobrir && chave.url.startsWith("data:"))

    fun cached(url: String, lado: Int = ANIM_MAX_DIM, cobrir: Boolean = false): AnimatedFrames? {
        val chave = Chave(url, lado, cobrir)
        if (!guardavel(chave)) return null
        return synchronized(lock) { cache[chave] }
    }

    fun isKnownStatic(url: String): Boolean = synchronized(lock) { staticKeys.containsKey(url) }

    suspend fun loadOrDecode(url: String, lado: Int = ANIM_MAX_DIM, cobrir: Boolean = false): AnimatedFrames? {
        val chave = Chave(url, lado, cobrir)
        val guardar = guardavel(chave)
        synchronized(lock) {
            if (guardar) cache[chave]?.let { return it }
            if (staticKeys.containsKey(url)) return null
        }
        val bytes = fetchBytes(url) ?: return null
        val contexto = currentCoroutineContext()
        val frames = decodeAnimated(bytes, lado, cobrir) { contexto.isActive }
        if (!guardar) return frames?.also { descartarDepois(it) }
        synchronized(lock) {
            if (frames == null) {
                staticKeys[url] = true
            } else {
                cache.put(chave, frames)?.let {
                    cacheBytes -= it.bytes
                    descartarDepois(it)
                }
                cacheBytes += frames.bytes
                trimLocked()
            }
        }
        return frames
    }

    private fun fetchBytes(url: String): ByteArray? {
        if (url.startsWith("data:")) {
            val i = url.indexOf("base64,")
            if (i < 0) return null
            return runCatching { Base64.getDecoder().decode(url.substring(i + 7)) }.getOrNull()
        }
        val abs = if (url.startsWith("/")) AstraShared.BASE_URL.trimEnd('/') + url else url
        return doDiscoDoCoil(abs) ?: doDiscoDoCoil(url) ?: get(http, abs) ?: get(ClienteCompartilhado.base, abs)
    }

    private fun doDiscoDoCoil(chave: String): ByteArray? = runCatching {
        val disco = SingletonImageLoader.get(PlatformContext.INSTANCE).diskCache ?: return null
        disco.openSnapshot(chave)?.use { guardado ->
            disco.fileSystem.read(guardado.data) { readByteArray() }
        }
    }.getOrNull()

    private fun get(client: OkHttpClient, url: String): ByteArray? = runCatching {
        client.newCall(Request.Builder().url(url).build()).execute().use { resp ->
            if (resp.isSuccessful) resp.body?.bytes() else null
        }
    }.getOrNull()
}
