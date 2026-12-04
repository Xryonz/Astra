package app.astra.desktop

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import org.koin.core.context.GlobalContext
import app.astra.desktop.ui.theme.EaseOutStd
import app.astra.desktop.prefs.DesktopPrefs
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.WindowPosition
import androidx.compose.ui.window.rememberWindowState
import app.astra.desktop.ui.DesktopAvatar
import app.astra.desktop.ui.LIcon
import app.astra.desktop.ui.UnreadCountBadge
import app.astra.desktop.ui.clickable
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.ui.theme.Text
import com.composables.icons.lucide.Lucide
import com.composables.icons.lucide.X
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.awt.GraphicsEnvironment
import java.awt.Toolkit
import java.util.concurrent.TimeUnit
import app.astra.desktop.ui.theme.Tipo

data class AvisoNaTela(
    val id: Long,
    val quem: String,
    val onde: String,
    val trecho: String,
    val avatarUrl: String?,
    val abrir: (() -> Unit)?,
    val conversa: String? = null,
    val quantidade: Int = 1,
)

object AvisosNaTela {
    private const val LIMITE = 3

    val vivos = mutableStateListOf<AvisoNaTela>()
    val saindo = mutableStateListOf<Long>()
    private var proximoId = 0L

    fun mostrar(
        quem: String,
        onde: String,
        trecho: String,
        avatarUrl: String?,
        abrir: (() -> Unit)? = null,
        conversa: String? = null,
    ) {
        val indice = vivos.indexOfFirst { conversa != null && it.conversa == conversa && it.id !in saindo }
        if (indice >= 0) {
            val antigo = vivos[indice]
            vivos[indice] = antigo.copy(
                quem = quem,
                onde = onde,
                trecho = trecho,
                avatarUrl = avatarUrl,
                abrir = abrir,
                quantidade = antigo.quantidade + 1,
            )
        } else {
            while (vivos.count { it.id !in saindo } >= LIMITE) dispensar(vivos.first { it.id !in saindo }.id)
            vivos.add(AvisoNaTela(proximoId++, quem, onde, trecho, avatarUrl, abrir, conversa))
        }
        tocarAvisoDeMensagem()
    }

    fun dispensar(id: Long) {
        if (id !in saindo) saindo.add(id)
    }

    fun dispensarSeNaoMudou(aviso: AvisoNaTela) {
        if (vivos.any { it.id == aviso.id && it.quantidade == aviso.quantidade }) dispensar(aviso.id)
    }

    fun remover(id: Long) {
        vivos.removeAll { it.id == id }
        saindo.remove(id)
    }
}

private val LARGURA = 340.dp
private val ALTURA = 84.dp
private val RESPIRO_ENTRE = 8.dp
private val MARGEM_DA_TELA = 16.dp
private val DESLOCAMENTO_DA_ENTRADA = 8.dp

private const val DURACAO_DO_AVISO_MS = 160

private const val SEGUNDOS_NA_TELA = 6

private const val ESPERA_DO_HYPRCTL_SEGUNDOS = 2L

private const val INDICE_DA_RESERVA_EMBAIXO = 3

private suspend fun areaReservadaEmbaixo(): Int = withContext(Dispatchers.IO) {
    if (!System.getProperty("os.name").orEmpty().startsWith("Linux")) return@withContext 0
    runCatching {
        val processo = ProcessBuilder("hyprctl", "monitors", "-j").redirectErrorStream(true).start()
        if (!processo.waitFor(ESPERA_DO_HYPRCTL_SEGUNDOS, TimeUnit.SECONDS)) {
            processo.destroyForcibly()
            return@runCatching 0
        }
        val monitores = Json.parseToJsonElement(processo.inputStream.bufferedReader().readText()).jsonArray
        val monitor = monitores.firstOrNull { it.jsonObject["focused"]?.jsonPrimitive?.boolean == true }
            ?: monitores.first()
        monitor.jsonObject["reserved"]?.jsonArray?.get(INDICE_DA_RESERVA_EMBAIXO)?.jsonPrimitive?.int ?: 0
    }.getOrDefault(0)
}

@Composable
fun AvisosDeMensagem() {
    AvisosNaTela.vivos.forEachIndexed { indice, aviso ->
        key(aviso.id) { JanelaDeAviso(aviso, indice) }
    }
}

@Composable
private fun JanelaDeAviso(aviso: AvisoNaTela, indice: Int) {
    val densidade = androidx.compose.ui.platform.LocalDensity.current
    val reservaEmbaixo by produceState<Int?>(null) { value = areaReservadaEmbaixo() }

    val tela = remember {
        runCatching {
            val cfg = GraphicsEnvironment.getLocalGraphicsEnvironment()
                .defaultScreenDevice.defaultConfiguration
            val bordas = Toolkit.getDefaultToolkit().getScreenInsets(cfg)
            val b = cfg.bounds
            (b.x + b.width - bordas.right) to (b.y + b.height - bordas.bottom)
        }.getOrNull()
    }

    val larguraPx = with(densidade) { LARGURA.roundToPx() }
    val alturaPx = with(densidade) { ALTURA.roundToPx() }
    val respiroPx = with(densidade) { RESPIRO_ENTRE.roundToPx() }
    val margemPx = with(densidade) { MARGEM_DA_TELA.roundToPx() }

    val (direita, baixoDaTela) = tela ?: run {
        LaunchedEffect(aviso.id) { AvisosNaTela.remover(aviso.id) }
        return
    }
    val baixo = baixoDaTela - (reservaEmbaixo ?: return)

    val x = direita - larguraPx - margemPx
    val y = baixo - margemPx - alturaPx - indice * (alturaPx + respiroPx)

    val posicao = WindowPosition(with(densidade) { x.toDp() }, with(densidade) { y.toDp() })
    val estado = rememberWindowState(position = posicao, size = DpSize(LARGURA, ALTURA))
    LaunchedEffect(posicao) { estado.position = posicao }

    Window(
        onCloseRequest = { AvisosNaTela.remover(aviso.id) },
        state = estado,
        undecorated = true,
        transparent = janelaAceitaTransparencia,
        resizable = false,
        alwaysOnTop = true,
        focusable = false,
        title = "",
    ) {
        CartaoDeAviso(aviso)
    }
}

@Composable
private fun ContadorDoAviso(quantidade: Int) {
    if (quantidade < 2) return
    Box(Modifier.padding(start = 6.dp).clearAndSetSemantics { contentDescription = "$quantidade mensagens novas" }) {
        UnreadCountBadge(quantidade, destaque = false)
    }
}

@Composable
private fun avisoSemMovimento(): Boolean {
    val preferencias by remember { GlobalContext.get().get<DesktopPrefs>() }.state.collectAsState()
    return preferencias.reduceMotionEff || !janelaAceitaTransparencia
}

@Composable
private fun CartaoDeAviso(aviso: AvisoNaTela) {
    val fonte = remember { MutableInteractionSource() }
    val sobMouse by fonte.collectIsHoveredAsState()
    val parado = avisoSemMovimento()
    val saindo = aviso.id in AvisosNaTela.saindo
    var chegou by remember { mutableStateOf(parado) }

    LaunchedEffect(Unit) { chegou = true }
    LaunchedEffect(sobMouse, aviso.quantidade) {
        if (sobMouse) return@LaunchedEffect
        delay(SEGUNDOS_NA_TELA * 1000L)
        AvisosNaTela.dispensarSeNaoMudou(aviso)
    }
    LaunchedEffect(saindo) {
        if (!saindo) return@LaunchedEffect
        if (!parado) delay(DURACAO_DO_AVISO_MS.toLong())
        AvisosNaTela.remover(aviso.id)
    }

    val realce = animateFloatAsState(if (sobMouse) 1f else 0f, tween(140), label = "realceDoAviso")
    val presenca by animateFloatAsState(
        targetValue = if (chegou && !saindo) 1f else 0f,
        animationSpec = tween(if (parado) 0 else DURACAO_DO_AVISO_MS, easing = EaseOutStd),
        label = "presencaDoAviso",
    )

    Box(
        Modifier
            .fillMaxSize()
            .graphicsLayer {
                alpha = presenca
                translationX = (1f - presenca) * DESLOCAMENTO_DA_ENTRADA.toPx()
            }
            .clip(RoundedCornerShape(10.dp))
            .background(Obsidian.overlay)
            .border(1.dp, Obsidian.borderDim, RoundedCornerShape(10.dp))
            .hoverable(fonte)
            .let {
                if (aviso.abrir == null || saindo) it
                else it.clickable(interactionSource = fonte, indication = null) {
                    aviso.abrir.invoke()
                    AvisosNaTela.dispensar(aviso.id)
                }
            },
    ) {
        Box(
            Modifier.fillMaxSize().drawBehind {
                drawRect(Obsidian.hover.copy(alpha = realce.value * 0.55f))
            },
        )

        Row(
            Modifier.fillMaxSize().padding(horizontal = 12.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            DesktopAvatar(aviso.avatarUrl, aviso.quem, 38)
            Spacer(Modifier.width(11.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        aviso.quem,
                        style = TextStyle(color = Obsidian.text1, fontSize = 13.sp, fontWeight = FontWeight.Medium),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    ContadorDoAviso(aviso.quantidade)
                    if (aviso.onde.isNotBlank()) {
                        Spacer(Modifier.width(7.dp))
                        Text(
                            aviso.onde,
                            style = Tipo.nota,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                Text(
                    aviso.trecho,
                    style = Tipo.rotulo,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.width(6.dp))
            Box(Modifier.size(20.dp), contentAlignment = Alignment.Center) {
                if (sobMouse) {
                    val fonteX = remember { MutableInteractionSource() }
                    val sobreX by fonteX.collectIsHoveredAsState()
                    Box(
                        Modifier
                            .size(20.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .background(if (sobreX) Obsidian.active else Color.Transparent)
                            .hoverable(fonteX)
                            .clickable(interactionSource = fonteX, indication = null) {
                                AvisosNaTela.dispensar(aviso.id)
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        LIcon(Lucide.X, tint = Obsidian.text3, size = 12.dp, rotulo = "Dispensar o aviso")
                    }
                }
            }
        }
    }
}
