package app.astra.desktop.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.LaunchedEffect
import app.astra.desktop.ui.theme.EaseOutSoft
import app.astra.desktop.ui.theme.EaseOutStd
import androidx.compose.runtime.State
import androidx.compose.runtime.rememberUpdatedState
import kotlinx.coroutines.delay
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import app.astra.desktop.ui.theme.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.astra.desktop.ui.theme.Obsidian
import coil3.compose.AsyncImage
import app.astra.desktop.net.RedeLog
import app.astra.mobile.core.network.dto.MemberRoleDto
import coil3.compose.AsyncImagePainter
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon

val FormaDeBotao = RoundedCornerShape(8.dp)
val FormaDoTextoSolto = RoundedCornerShape(6.dp)
val FolgaDoTextoSolto = 4.dp

private const val APERTO_MS = 120
private const val ENTRADA_DO_POP_MS = 240

@Composable
fun Modifier.clickScale(
    interactionSource: MutableInteractionSource,
    pressedScale: Float = 0.96f,
    formaDoFoco: Shape = RoundedCornerShape(8.dp),
    folgaDoFoco: Dp = 0.dp,
    corDoFoco: Color = Obsidian.accent,
): Modifier {
    val reduce = LocalReduceMotion.current
    val pressed by interactionSource.collectIsPressedAsState()
    val escala = animateFloatAsState(
        targetValue = if (pressed && !reduce) pressedScale else 1f,
        animationSpec = tween(durationMillis = APERTO_MS, easing = EaseOutStd),
        label = "clickScale",
    )
    return graphicsLayer { scaleX = escala.value; scaleY = escala.value }
        .anelDeFoco(formaDoFoco, folgaDoFoco, corDoFoco)
}

@Composable
fun Modifier.apertoDoLink(interactionSource: MutableInteractionSource): Modifier =
    clickScale(interactionSource, formaDoFoco = FormaDoTextoSolto, folgaDoFoco = FolgaDoTextoSolto)

@Composable
fun Modifier.veuDoAperto(
    interactionSource: MutableInteractionSource,
    forma: Shape = RoundedCornerShape(8.dp),
    folga: Dp = 0.dp,
    formaDoFoco: Shape = forma,
    folgaDoFoco: Dp = folga,
    corDoVeu: Color = Obsidian.text1,
): Modifier {
    val apertado by interactionSource.collectIsPressedAsState()
    val veu = corDoVeu.copy(alpha = alfaDeUmDegrau(Obsidian.hover, Obsidian.active, Obsidian.text1))
    val presenca = animateFloatAsState(
        targetValue = if (apertado) 1f else 0f,
        animationSpec = if (LocalReduceMotion.current) snap() else tween(APERTO_MS, easing = EaseOutStd),
        label = "veuDoAperto",
    )
    return anelDeFoco(formaDoFoco, folgaDoFoco).drawWithContent {
        drawContent()
        val presente = presenca.value
        if (presente == 0f) return@drawWithContent
        val folgaPx = folga.toPx()
        val area = Size(size.width + folgaPx * 2, size.height + folgaPx * 2)
        translate(-folgaPx, -folgaPx) {
            drawOutline(forma.createOutline(area, layoutDirection, this), veu, alpha = presente)
        }
    }
}

private fun somaDosCanais(cor: Color) = cor.red + cor.green + cor.blue

private fun alfaDeUmDegrau(hover: Color, active: Color, texto: Color): Float =
    (somaDosCanais(active) - somaDosCanais(hover)) / (somaDosCanais(texto) - somaDosCanais(hover))

@Composable
fun Modifier.anelDeFoco(
    forma: Shape = RoundedCornerShape(8.dp),
    folga: Dp = 0.dp,
    corDoFoco: Color = Obsidian.accent,
): Modifier {
    var focado by remember { mutableStateOf(false) }
    val modoDeEntrada = LocalInputModeManager.current
    return onFocusChanged { focado = it.isFocused }
        .drawWithContent {
            drawContent()
            if (!focado || modoDeEntrada.inputMode != InputMode.Keyboard) return@drawWithContent
            val traco = Stroke(width = 2.dp.toPx())
            val folgaPx = folga.toPx()
            val area = Size(size.width + folgaPx * 2, size.height + folgaPx * 2)
            translate(-folgaPx, -folgaPx) {
                when (val contorno = forma.createOutline(area, layoutDirection, this)) {
                    is Outline.Rectangle -> drawRect(corDoFoco, size = area, style = traco)
                    is Outline.Rounded -> drawPath(Path().apply { addRoundRect(contorno.roundRect) }, corDoFoco, style = traco)
                    is Outline.Generic -> drawPath(contorno.path, corDoFoco, style = traco)
                }
            }
        }
}

fun bordaDoCampo(focado: Boolean, emRepouso: Color = Obsidian.borderDim): Color =
    if (focado) Obsidian.accent else emRepouso

@Composable
fun Modifier.bordaDoCampo(forma: Shape, emRepouso: Color = Obsidian.borderDim): Modifier {
    var focado by remember { mutableStateOf(false) }
    return onFocusChanged { focado = it.hasFocus }.border(1.dp, bordaDoCampo(focado, emRepouso), forma)
}

@Composable
fun CartaoInterno(
    modifier: Modifier = Modifier,
    fundo: Color = Obsidian.raised,
    borda: Boolean = true,
    padding: PaddingValues = PaddingValues(horizontal = 12.dp, vertical = 10.dp),
    conteudo: @Composable ColumnScope.() -> Unit,
) {
    val forma = RoundedCornerShape(8.dp)
    Column(
        modifier
            .fillMaxWidth()
            .clip(forma)
            .background(fundo)
            .then(if (borda) Modifier.border(1.dp, Obsidian.borderDim, forma) else Modifier)
            .padding(padding),
        content = conteudo,
    )
}

@Composable
fun LIcon(
    icon: ImageVector,
    modifier: Modifier = Modifier,
    tint: Color = Obsidian.text2,
    size: Dp = 16.dp,
    rotulo: String? = null,
) {
    Image(
        imageVector = icon,
        contentDescription = rotulo,
        modifier = modifier.size(size),
        colorFilter = ColorFilter.tint(tint),
    )
}

@Composable
fun DesktopAvatar(url: String?, name: String, sizeDp: Int, animar: Boolean = false, fundo: Color = Obsidian.overlay) {
    val podeAnimar = !url.isNullOrBlank() && mightAnimate(url) && !fotoSabidamenteParada(url) &&
        !LocalReduceMotion.current
    val sobre = remember { MutableInteractionSource() }
    val comOMouse by sobre.collectIsHoveredAsState()
    Box(
        modifier = Modifier
            .size(sizeDp.dp)
            .then(if (podeAnimar) Modifier.hoverable(sobre) else Modifier)
            .pointerHoverIcon(PointerIcon.Hand),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier.fillMaxSize().clip(CircleShape).background(fundo),
            contentAlignment = Alignment.Center,
        ) {
            if (!url.isNullOrBlank() && !imagemMorreu(url)) {
                val quadros = if (podeAnimar && (animar || comOMouse)) {
                    lembrarQuadrosDaFoto(url, with(LocalDensity.current) { sizeDp.dp.roundToPx() })
                } else {
                    null
                }
                AsyncImage(
                    model = url,
                    contentDescription = if (quadros == null) name else null,
                    modifier = Modifier.fillMaxSize().graphicsLayer { alpha = if (quadros == null) 1f else 0f },
                    contentScale = ContentScale.Crop,
                    onState = { lembrarQueMorreu(url, it) },
                )
                if (quadros != null) FotoAnimada(quadros, name, Modifier.fillMaxSize())
            } else {
                Text(
                    text = name.take(1).uppercase(),
                    style = TextStyle(color = Obsidian.accent, fontSize = (sizeDp * 0.42f).sp),
                )
            }
        }
    }
}

val LocalReduceMotion = compositionLocalOf { false }

data class MinhaConta(val id: String? = null, val usuario: String? = null)
val LocalMinhaConta = staticCompositionLocalOf { MinhaConta() }

val LocalCoresDeCargo = staticCompositionLocalOf<Map<String, CorDoNome>> { emptyMap() }

class MencaoClicavel {
    var abrir: (usuario: String) -> Unit = {}
}
val LocalMencaoClicavel = staticCompositionLocalOf { MencaoClicavel() }

class AcoesDoPerfil(
    val chamar: (usuario: String, titulo: String) -> Unit = { _, _ -> },
    val editarPerfil: () -> Unit = {},
    val abrirNaColuna: (userId: String, cargos: List<MemberRoleDto>) -> Unit = { _, _ -> },
)
val LocalAcoesDoPerfil = staticCompositionLocalOf { AcoesDoPerfil() }

class PuloParaMensagem {
    var estaCarregada: (messageId: String) -> Boolean = { false }
    var pular: (messageId: String) -> Unit = {}
}
val LocalPuloParaMensagem = staticCompositionLocalOf { PuloParaMensagem() }

val LocalWindowActive = compositionLocalOf { true }

@Composable
internal fun pulsoBreve(id: String, chave: Any?, piso: Float, meiaVoltaMs: Int): State<Float> {
    val brilho = remember { Animatable(1f) }
    val quietoAgora = LocalReduceMotion.current || !LocalWindowActive.current
    val quieto by rememberUpdatedState(quietoAgora)
    LaunchedEffect(quietoAgora) { if (quietoAgora) brilho.snapTo(1f) }
    LaunchedEffect(id, chave) {
        if (PulsosJaDados.registrar(id, chave)) return@LaunchedEffect
        if (quieto) {
            brilho.snapTo(1f)
            return@LaunchedEffect
        }
        repeat(PULSOS_DO_AVISO) {
            brilho.animateTo(piso, tween(meiaVoltaMs, easing = EaseOutSoft))
            brilho.animateTo(1f, tween(meiaVoltaMs, easing = EaseOutSoft))
        }
    }
    return brilho.asState()
}

internal object PulsosJaDados {
    private val ultimo = HashMap<String, Any?>()

    fun registrar(id: String, chave: Any?): Boolean {
        if (ultimo.containsKey(id) && ultimo[id] == chave) return true
        ultimo[id] = chave
        return false
    }

    fun esquecerOsLidos(naoLidos: Set<String>) {
        ultimo.keys.removeAll { it.startsWith(PREFIXO_DO_NAO_LIDO) && it.removePrefix(PREFIXO_DO_NAO_LIDO) !in naoLidos }
    }
}

internal const val PREFIXO_DO_NAO_LIDO = "naoLido:"

private const val PULSOS_DO_AVISO = 3

val LocalJanelaNaTela = compositionLocalOf { true }

val LocalFundoLiso = staticCompositionLocalOf { false }

data class RenderPrefs(val auroraOctaves: Int = 3)
val LocalRenderPrefs = staticCompositionLocalOf { RenderPrefs() }

val LocalMsgFontScale = staticCompositionLocalOf { 1f }
data class MsgDensity(val topDp: Int = 10, val groupedTopDp: Int = 2)
val LocalMsgDensity = staticCompositionLocalOf { MsgDensity() }

private const val CASCADE_MAX = 14

@Composable
fun CascadeIn(
    index: Int,
    listKey: Any?,
    stepMs: Long = 26L,
    startDelayMs: Long = 0L,
    translateY: Dp = 10.dp,
    content: @Composable () -> Unit,
) {
    val semMovimento = LocalReduceMotion.current
    val animate = index in 0 until CASCADE_MAX
    val enter = remember(listKey) { Animatable(if (animate && !semMovimento) 0f else 1f) }
    LaunchedEffect(listKey, semMovimento) {
        if (enter.value >= 1f) return@LaunchedEffect
        if (semMovimento) {
            enter.snapTo(1f)
            return@LaunchedEffect
        }
        delay(startDelayMs + index * stepMs)
        enter.animateTo(1f, tween(230, easing = EaseOutStd))
    }
    Box(
        Modifier.graphicsLayer {
            alpha = enter.value
            translationY = (1f - enter.value) * translateY.toPx()
        },
    ) {
        content()
    }
}

private const val VOLTA_DOS_PONTOS_DIGITANDO_MS = 560
private const val DEFASAGEM_DOS_PONTOS = 0.25f

private fun alturaDoPontoDigitando(fase: Float, indice: Int): Float {
    val local = (fase - indice * DEFASAGEM_DOS_PONTOS + 1f) % 1f
    return -3f * FastOutSlowInEasing.transform(idaEVolta(local))
}

@Composable
fun TypingDots(color: Color = Obsidian.text3, dotSize: Dp = 4.dp) {
    if (LocalReduceMotion.current) {
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            repeat(3) { Box(Modifier.size(dotSize).clip(CircleShape).background(color)) }
        }
        return
    }
    val fase = faseDeEnfeite(VOLTA_DOS_PONTOS_DIGITANDO_MS, repouso = 0f)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        repeat(3) { i ->
            Box(
                Modifier
                    .size(dotSize)
                    .graphicsLayer { translationY = alturaDoPontoDigitando(fase.value, i) * density }
                    .clip(CircleShape)
                    .background(color),
            )
        }
    }
}

@Composable
fun PopIn(content: @Composable () -> Unit) {
    val semMovimento = LocalReduceMotion.current
    val vis = remember { MutableTransitionState(false).apply { targetState = true } }
    AnimatedVisibility(
        visibleState = vis,
        enter = if (semMovimento) EnterTransition.None else scaleIn(
            animationSpec = tween(ENTRADA_DO_POP_MS, easing = EaseOutStd),
            initialScale = 0.4f,
        ) + fadeIn(tween(120)),
        exit = if (semMovimento) ExitTransition.None else
            scaleOut(tween(150), targetScale = 0.55f) + fadeOut(tween(130)),
    ) {
        content()
    }
}

private val urlsMortas = object : LinkedHashMap<String, Int>(64, 0.75f, true) {
    override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Int>) = size > 512
}

private val rodadaAtual = mutableIntStateOf(0)

internal val rodadaDasImagens: Int get() = rodadaAtual.intValue

fun tentarDeNovoAsImagens() {
    rodadaAtual.intValue++
}

internal fun imagemMorreu(url: String?): Boolean {
    if (url == null) return false
    val rodada = rodadaAtual.intValue
    return synchronized(urlsMortas) { urlsMortas[url] == rodada }
}

internal fun lembrarQueMorreu(url: String?, estado: AsyncImagePainter.State) {
    if (url == null || estado !is AsyncImagePainter.State.Error) return
    val rodada = rodadaAtual.intValue
    val anterior = synchronized(urlsMortas) { urlsMortas.put(url, rodada) }
    if (anterior != rodada) RedeLog.imagemMorreu(url)
}
