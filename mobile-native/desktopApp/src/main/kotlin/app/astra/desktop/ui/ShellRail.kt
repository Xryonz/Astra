package app.astra.desktop.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.LazyListLayoutInfo
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.onPointerEvent
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import androidx.compose.ui.zIndex
import app.astra.desktop.PedidoDeFora
import app.astra.desktop.prefs.DesktopPrefs
import app.astra.desktop.shell.Selection
import app.astra.desktop.ui.theme.DmSerif
import app.astra.desktop.ui.theme.EaseOutStd
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.ui.theme.Text
import app.astra.mobile.core.network.dto.ServerDto
import coil3.compose.AsyncImage
import com.composables.icons.lucide.Bell
import com.composables.icons.lucide.BellOff
import com.composables.icons.lucide.CheckCheck
import com.composables.icons.lucide.Compass
import com.composables.icons.lucide.Copy
import com.composables.icons.lucide.Link
import com.composables.icons.lucide.LogOut
import com.composables.icons.lucide.Lucide
import com.composables.icons.lucide.Plus
import com.composables.icons.lucide.Settings
import com.composables.icons.lucide.Sparkle
import com.composables.icons.lucide.Trash2
import com.composables.icons.lucide.UserPlus
import com.composables.icons.lucide.Users
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.koin.core.context.GlobalContext
import kotlin.math.abs

@Composable
internal fun Rail(
    servers: List<ServerDto>,
    selection: Selection,
    myId: String?,
    mutedServers: Set<String>,
    sussurroNaoLido: Boolean,
    constelacoesComNovidade: Set<String>,
    carregado: Boolean,
    canManageSelected: (String) -> Boolean,
    onOpenServerSettings: (String) -> Unit,
    onSelect: (Selection) -> Unit,
    onLeaveServer: (String) -> Unit,
    onDeleteServer: (String) -> Unit,
    onCreateServer: (name: String) -> Unit,
    onToggleServerMute: (String) -> Unit,
    onMarkServerRead: (String) -> Unit,
    onAddMember: (serverId: String, username: String, onResult: (String?) -> Unit) -> Unit,
    onJoinInvite: (raw: String, onResult: (String?) -> Unit) -> Unit,
) {
    val clipboard = LocalClipboardManager.current
    var inviteFor by remember { mutableStateOf<ServerDto?>(null) }
    var convite by remember { mutableStateOf<String?>(null) }
    val pedidoDeConvite by PedidoDeFora.convite.collectAsState()
    LaunchedEffect(pedidoDeConvite) {
        val codigo = pedidoDeConvite ?: return@LaunchedEffect
        PedidoDeFora.convite.value = null
        convite = codigo
    }
    val prefs = remember { GlobalContext.get().get<DesktopPrefs>() }
    var ordem by remember { mutableStateOf(prefs.ordemDasConstelacoes()) }
    val naOrdem = remember(servers, ordem) { naOrdemEscolhida(servers, ordem) }
    val arrasto = remember { ArrastoDaRail() }
    val estadoDaLista = rememberLazyListState()
    var conhecidas by remember { mutableStateOf<Set<String>?>(null) }
    var nascendo by remember { mutableStateOf(emptySet<String>()) }
    LaunchedEffect(carregado, servers) {
        if (!carregado) return@LaunchedEffect
        val ids = servers.mapTo(HashSet()) { it.id }
        val antes = conhecidas
        if (antes != null) {
            val novas = ids - antes
            if (novas.isNotEmpty()) nascendo = nascendo + novas
        }
        conhecidas = ids
    }
    val corDoFio = Obsidian.borderMid
    val zona = with(LocalDensity.current) { ZONA_DE_ROLAGEM.toPx() }
    val teto = with(LocalDensity.current) { PASSO_DA_ROLAGEM.toPx() }
    val itensAgora by rememberUpdatedState(naOrdem)
    val comecarOArrasto: (Float) -> Unit = { x ->
        val lista = itensAgora
        val i = if (lista.size < 2) null else itemSob(estadoDaLista.layoutInfo, x, lista.size)
        if (i != null) {
            arrasto.id = lista[i].id
            arrasto.indice = i
            arrasto.mexeu = false
            arrasto.pontoX = x
        }
    }
    val acompanharOPonteiro = {
        val lista = itensAgora
        val ondeEstaAgora = lista.indexOfFirst { it.id == arrasto.id }
        if (ondeEstaAgora < 0) {
            arrasto.soltar()
        } else {
            arrasto.indice = ondeEstaAgora
            val alvo = alvoEm(estadoDaLista.layoutInfo, arrasto.pontoX, lista.size)
            if (alvo >= 0 && alvo != ondeEstaAgora) {
                val ids = lista.map { it.id }.toMutableList()
                ids.add(alvo, ids.removeAt(ondeEstaAgora))
                ordem = ids
                arrasto.indice = alvo
                arrasto.mexeu = true
            }
        }
    }
    val soltarOArrasto = {
        val mexeu = arrasto.mexeu
        arrasto.soltar()
        if (mexeu) prefs.guardarOrdemDasConstelacoes(ordem)
    }
    LaunchedEffect(arrasto.arrastando) {
        if (!arrasto.arrastando) return@LaunchedEffect
        while (true) {
            withFrameNanos { }
            val largura = estadoDaLista.layoutInfo.viewportSize.width.toFloat()
            val velocidade = velocidadeDaBorda(arrasto.pontoX, largura, zona, teto)
            if (velocidade != 0f) {
                estadoDaLista.scrollBy(velocidade)
                acompanharOPonteiro()
            }
        }
    }
    val reduzir = LocalReduceMotion.current
    val escopoDaRoda = rememberCoroutineScope()
    val densidade = LocalDensity.current
    val passoDaRoda = with(densidade) { PASSO_DA_RODA.toPx() }
    val passoDoItem = with(densidade) { (LADO_DO_CARTAO.roundToPx() + ESPACO_ENTRE_ITENS.roundToPx()).toFloat() }
    val ladoDoItem = with(densidade) { LADO_DO_CARTAO.roundToPx().toFloat() }
    val indicador = remember { IndicadorComCauda() }
    val indiceAberto = when (selection) {
        is Selection.Server -> naOrdem.indexOfFirst { it.id == selection.id }.takeIf { it >= 0 }
        is Selection.Discover -> naOrdem.size + 1
        else -> null
    }
    LaunchedEffect(indiceAberto, passoDoItem, ladoDoItem, reduzir) {
        indicador.ir(indiceAberto, passoDoItem, ladoDoItem, reduzir)
    }
    Row(
        modifier = Modifier.fillMaxHeight().marcoDoTour(Marco.CONSTELACOES),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier.fillMaxHeight().aspectRatio(1f),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.size(TAMANHO_DO_ITEM)) {
                RailItem(
                    active = selection is Selection.Dms,
                    onClick = { onSelect(Selection.Dms) },
                    rotulo = "sussurros",
                ) {
                    Image(
                        painter = painterResource("astra-glyph-64.png"),
                        contentDescription = null,
                        modifier = Modifier.size(LADO_DO_GLIFO),
                    )
                }
                if (sussurroNaoLido) {
                    MarcaDeNovidade(Modifier.align(Alignment.TopEnd).offset(x = 4.dp, y = (-4).dp))
                }
            }
        }
        Box(Modifier.width(LARGURA_DO_FIO_DA_CASA).height(1.dp).background(corDoFio))
        LazyRow(
            state = estadoDaLista,
            modifier = Modifier
                .weight(1f, fill = false)
                .fillMaxHeight()
                .rolagemPelaRoda(estadoDaLista, escopoDaRoda, passoDaRoda)
                .arrastoDaRail(arrasto, comecarOArrasto, acompanharOPonteiro, soltarOArrasto)
                .fioDasEstrelas(estadoDaLista, naOrdem.size, corDoFio)
                .indicadorDeslizante(indicador, estadoDaLista, passoDoItem),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(ESPACO_ENTRE_ITENS),
        ) {
            itemsIndexed(naOrdem, key = { _, srv -> srv.id }) { indice, srv ->
                var confirmLeave by remember(srv.id) { mutableStateOf(false) }
                var confirmDelete by remember(srv.id) { mutableStateOf(false) }
                val isOwner = srv.ownerId == myId
                val naMao = arrasto.id == srv.id
                Box(
                    Modifier
                        .zIndex(if (naMao) 1f else 0f)
                        .graphicsLayer {
                            if (!naMao) return@graphicsLayer
                            val fatia = estadoDaLista.layoutInfo.visibleItemsInfo
                                .firstOrNull { it.index == indice } ?: return@graphicsLayer
                            translationX = arrasto.pontoX - (fatia.offset + fatia.size / 2f)
                            scaleX = ESCALA_NA_MAO
                            scaleY = ESCALA_NA_MAO
                        },
                ) {
                EditorialContextMenu(entries = {
                    buildList {
                        add(MenuEntry.Item("convidar pessoas", icon = Lucide.Users) { inviteFor = srv })
                        srv.inviteCode?.let { code ->
                            add(MenuEntry.Item("copiar link do convite", icon = Lucide.Link) {
                                clipboard.setText(AnnotatedString(inviteLink(code)))
                            })
                        }
                        add(MenuEntry.Item(if (srv.id in mutedServers) "reativar constelação" else "silenciar constelação", icon = if (srv.id in mutedServers) Lucide.Bell else Lucide.BellOff) { onToggleServerMute(srv.id) })
                        add(MenuEntry.Item("marcar tudo como lido", icon = Lucide.CheckCheck) { onMarkServerRead(srv.id) })
                        add(MenuEntry.Item("copiar ID", icon = Lucide.Copy) { clipboard.setText(AnnotatedString(srv.id)) })
                        if (isOwner || canManageSelected(srv.id)) {
                            add(MenuEntry.Separator)
                            add(MenuEntry.Item("configurações", icon = Lucide.Settings) { onOpenServerSettings(srv.id) })
                        }
                        add(MenuEntry.Separator)
                        if (isOwner) add(MenuEntry.Item("excluir constelação", danger = true, icon = Lucide.Trash2) { confirmDelete = true })
                        else add(MenuEntry.Item("sair da constelação", danger = true, icon = Lucide.LogOut) { confirmLeave = true })
                    }
                }) {
                if (confirmLeave) {
                    Confirmacao(
                        titulo = "sair de ${srv.name}",
                        consequencia = AO_SAIR_DA_CONSTELACAO,
                        acao = "sair",
                        cancelar = "ficar",
                        aoConfirmar = {
                            confirmLeave = false
                            onLeaveServer(srv.id)
                        },
                        aoFechar = { confirmLeave = false },
                    )
                }
                if (confirmDelete) {
                    Confirmacao(
                        titulo = "excluir ${srv.name}",
                        consequencia = AO_EXCLUIR_A_CONSTELACAO,
                        acao = "excluir",
                        aoConfirmar = {
                            confirmDelete = false
                            onDeleteServer(srv.id)
                        },
                        aoFechar = { confirmDelete = false },
                    )
                }
                val novidade = srv.id in constelacoesComNovidade
                val acabouDeChegar = carregado && conhecidas?.contains(srv.id) == false
                EstrelaDaRail(
                    rotulo = srv.name,
                    nomeAcessivel = if (novidade) "${srv.name}, mensagens novas" else srv.name,
                    aberta = (selection as? Selection.Server)?.id == srv.id,
                    novidade = novidade,
                    silenciada = srv.id in mutedServers,
                    nascendo = acabouDeChegar || srv.id in nascendo,
                    aoFormar = { nascendo = nascendo - srv.id },
                    aoTocar = { onSelect(Selection.Server(srv.id)) },
                ) {
                    if (!srv.iconUrl.isNullOrBlank() && !imagemMorreu(srv.iconUrl)) {
                        AsyncImage(
                            model = srv.iconUrl,
                            contentDescription = null,
                            modifier = Modifier.fillMaxSize(),
                            contentScale = ContentScale.Crop,
                            onState = { lembrarQueMorreu(srv.iconUrl, it) },
                        )
                    } else {
                        Text(
                            text = srv.name.take(1).uppercase(),
                            style = TextStyle(color = Obsidian.accent, fontSize = 17.sp, fontFamily = DmSerif),
                            modifier = Modifier.clearAndSetSemantics { },
                        )
                    }
                }
                }
                }
            }
            item(key = "create-server") { CreateServerButton(onCreateServer, onOpenJoin = { convite = "" }) }
            item(key = "descobrir") {
                EstrelaDaRail(
                    rotulo = "descobrir",
                    nomeAcessivel = "descobrir",
                    aberta = selection is Selection.Discover,
                    apagada = true,
                    aoTocar = { onSelect(Selection.Discover) },
                ) {
                    LIcon(
                        Lucide.Compass,
                        tint = if (selection is Selection.Discover) Obsidian.accent else Obsidian.text3,
                        size = 18.dp,
                    )
                }
            }
        }
    }
    inviteFor?.let { srv ->
        InvitePeopleDialog(
            serverName = srv.name,
            inviteCode = srv.inviteCode,
            onAdd = { username, onResult -> onAddMember(srv.id, username, onResult) },
            onClose = { inviteFor = null },
        )
    }
    convite?.let { codigo ->
        key(codigo) {
            JoinByInviteDialog(onJoin = onJoinInvite, onClose = { convite = null }, codigoInicial = codigo)
        }
    }
}

private val TAMANHO_DO_ITEM = 34.dp
private val LADO_DO_GLIFO = 20.dp
private val ESPACO_ENTRE_ITENS = 4.dp
private val ZONA_DE_ROLAGEM = 56.dp
private val PASSO_DA_ROLAGEM = 9.dp
private val PASSO_DA_RODA = 40.dp
private const val ESCALA_NA_MAO = 1.06f
private const val INDICADOR_MS = 160
private const val INDICADOR_LENTO_MS = 220
private const val ALFA_DA_BORDA_DO_CARTAO = 0.55f

private class IndicadorComCauda {
    val inicio = Animatable(0f)
    val fim = Animatable(0f)
    val presenca = Animatable(0f)

    suspend fun ir(indice: Int?, passo: Float, lado: Float, reduzir: Boolean) {
        coroutineScope {
            val rapida = tween<Float>(INDICADOR_MS, easing = EaseOutStd)
            if (indice == null) {
                if (reduzir) presenca.snapTo(0f) else presenca.animateTo(0f, rapida)
                return@coroutineScope
            }
            val novoInicio = indice * passo
            val novoFim = novoInicio + lado
            if (reduzir || presenca.targetValue == 0f) {
                inicio.snapTo(novoInicio)
                fim.snapTo(novoFim)
                if (reduzir) presenca.snapTo(1f) else presenca.animateTo(1f, rapida)
                return@coroutineScope
            }
            val paraAFrente = novoInicio > inicio.value
            val lenta = tween<Float>(INDICADOR_LENTO_MS, easing = EaseOutStd)
            launch { inicio.animateTo(novoInicio, if (paraAFrente) lenta else rapida) }
            launch { fim.animateTo(novoFim, if (paraAFrente) rapida else lenta) }
            launch { presenca.animateTo(1f, rapida) }
        }
    }
}

@OptIn(ExperimentalComposeUiApi::class)
private fun Modifier.rolagemPelaRoda(
    estado: LazyListState,
    escopo: CoroutineScope,
    passo: Float,
): Modifier = onPointerEvent(PointerEventType.Scroll) { evento ->
    val toque = evento.changes.firstOrNull() ?: return@onPointerEvent
    if (toque.isConsumed) return@onPointerEvent
    val giro = toque.scrollDelta
    escopo.launch { estado.scrollBy((giro.x + giro.y) * passo) }
    toque.consume()
}

private fun Modifier.indicadorDeslizante(
    indicador: IndicadorComCauda,
    estado: LazyListState,
    passo: Float,
): Modifier = drawBehind {
    val alfa = indicador.presenca.value
    if (alfa <= 0f) return@drawBehind
    val rolagem = estado.firstVisibleItemIndex * passo + estado.firstVisibleItemScrollOffset
    val lado = LADO_DO_CARTAO.roundToPx().toFloat()
    val origem = Offset(indicador.inicio.value - rolagem, (size.height - lado) / 2f)
    val tamanho = Size(indicador.fim.value - indicador.inicio.value, lado)
    val canto = CornerRadius(CANTO_DO_CARTAO.toPx())
    val traco = 1.dp.toPx()
    val meioTraco = traco / 2f
    clipRect {
        drawRoundRect(Obsidian.overlay.copy(alpha = alfa), origem, tamanho, canto)
        drawRoundRect(
            Obsidian.accent.copy(alpha = ALFA_DA_BORDA_DO_CARTAO * alfa),
            origem + Offset(meioTraco, meioTraco),
            Size(tamanho.width - traco, tamanho.height - traco),
            CornerRadius(canto.x - meioTraco),
            style = Stroke(traco),
        )
    }
}

private fun naOrdemEscolhida(servers: List<ServerDto>, ordem: List<String>): List<ServerDto> {
    if (ordem.isEmpty() || servers.size < 2) return servers
    val porId = servers.associateBy { it.id }
    val escolhidas = ordem.mapNotNull { porId[it] }
    if (escolhidas.isEmpty()) return servers
    val jaPostas = escolhidas.mapTo(HashSet()) { it.id }
    return escolhidas + servers.filterNot { it.id in jaPostas }
}

private class ArrastoDaRail {
    var id by mutableStateOf<String?>(null)
    var indice by mutableStateOf(-1)
    var mexeu by mutableStateOf(false)
    var pontoX by mutableStateOf(0f)
    val arrastando: Boolean get() = id != null
    fun soltar() {
        id = null
        indice = -1
        mexeu = false
        pontoX = 0f
    }
}

private fun alvoEm(info: LazyListLayoutInfo, x: Float, quantas: Int): Int {
    val itens = info.visibleItemsInfo.filter { it.index < quantas }
    if (itens.isEmpty()) return -1
    return itens.minByOrNull { abs(x - (it.offset + it.size / 2f)) }?.index ?: -1
}

private fun itemSob(info: LazyListLayoutInfo, x: Float, quantas: Int): Int? =
    info.visibleItemsInfo.firstOrNull {
        it.index < quantas && x >= it.offset && x < it.offset + it.size
    }?.index

private fun velocidadeDaBorda(x: Float, largura: Float, zona: Float, teto: Float): Float {
    if (largura <= 0f || zona <= 0f) return 0f
    return when {
        x < zona -> -teto * ((zona - x) / zona).coerceIn(0f, 1f)
        x > largura - zona -> teto * ((x - (largura - zona)) / zona).coerceIn(0f, 1f)
        else -> 0f
    }
}

private fun Modifier.arrastoDaRail(
    arrasto: ArrastoDaRail,
    aoComecar: (Float) -> Unit,
    acompanhar: () -> Unit,
    aoSoltar: () -> Unit,
): Modifier = this.pointerInput(Unit) {
    detectDragGesturesAfterLongPress(
        onDragStart = { aoComecar(it.x) },
        onDrag = { change, _ ->
            if (arrasto.arrastando) {
                change.consume()
                arrasto.pontoX = change.position.x
                acompanhar()
            }
        },
        onDragEnd = { if (arrasto.arrastando) aoSoltar() },
        onDragCancel = { if (arrasto.arrastando) aoSoltar() },
    )
}

@Composable
private fun CreateServerButton(
    onCreateServer: (name: String) -> Unit,
    onOpenJoin: () -> Unit,
) {
    var menuOpen by remember { mutableStateOf(false) }
    var criando by remember { mutableStateOf(false) }
    Box {
        EstrelaDaRail(
            rotulo = if (menuOpen) null else "adicionar",
            nomeAcessivel = "adicionar constelação",
            aberta = false,
            apagada = true,
            aoTocar = { menuOpen = true },
        ) {
            LIcon(Lucide.Plus, tint = Obsidian.text3, size = 20.dp, modifier = Modifier.clearAndSetSemantics { })
        }
        if (menuOpen) {
            Popup(
                popupPositionProvider = RailMenuAbaixo,
                onDismissRequest = { menuOpen = false },
                properties = PopupProperties(focusable = true),
            ) {
                Column(
                    Modifier
                        .popupReveal()
                        .widthIn(min = 170.dp, max = 230.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(Obsidian.overlay)
                        .border(1.dp, Obsidian.borderDim, RoundedCornerShape(10.dp))
                        .padding(4.dp),
                ) {
                    CreateMenuRow(icon = Lucide.Sparkle, label = "criar constelação") {
                        menuOpen = false
                        criando = true
                    }
                    CreateMenuRow(icon = Lucide.Link, label = "entrar com convite") { menuOpen = false; onOpenJoin() }
                }
            }
        }
    }
    if (criando) {
        EditorialInputDialog(
            title = "nova constelação",
            placeholder = "nome da constelação",
            initial = "",
            confirmLabel = "criar",
            channelType = false,
            onDismiss = { criando = false },
            onConfirm = { name, _ -> onCreateServer(name) },
        )
    }
}

@Composable
private fun CreateMenuRow(
    label: String,
    icon: ImageVector,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val hovered by interaction.collectIsHoveredAsState()
    val bg by animateColorAsState(if (hovered) Obsidian.hover else Color.Transparent, tween(100))
    Row(
        Modifier
            .fillMaxWidth()
            .veuDoAperto(interaction, forma = RoundedCornerShape(6.dp))
            .clip(RoundedCornerShape(6.dp))
            .background(bg)
            .hoverable(interaction)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LIcon(icon, tint = Obsidian.accent, size = 14.dp)
        Spacer(Modifier.width(9.dp))
        Text(label, style = TextStyle(color = if (hovered) Obsidian.text1 else Obsidian.text2, fontSize = 13.sp))
    }
}

private object RailMenuAbaixo : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset = IntOffset(
        x = anchorBounds.left.coerceAtMost(windowSize.width - popupContentSize.width).coerceAtLeast(0),
        y = (anchorBounds.bottom + 8).coerceAtMost(windowSize.height - popupContentSize.height).coerceAtLeast(0),
    )
}

private fun Modifier.fioDasEstrelas(estado: LazyListState, estrelas: Int, cor: Color): Modifier = drawBehind {
    val itens = estado.layoutInfo.visibleItemsInfo
    if (itens.isEmpty()) return@drawBehind
    val y = size.height / 2f
    val espessura = 1.dp.toPx()
    fun centro(indice: Int): Float? = itens.firstOrNull { it.index == indice }?.let { it.offset + it.size / 2f }
    val fimSolido = when {
        estrelas == 0 -> 0f
        itens.first().index >= estrelas -> 0f
        else -> centro(estrelas - 1) ?: size.width
    }
    if (fimSolido > 0f) drawLine(cor, Offset(0f, y), Offset(fimSolido, y), espessura)
    val descobrir = estrelas + 1
    val fimTracejado = centro(descobrir) ?: if (itens.last().index < descobrir) size.width else 0f
    if (fimTracejado > fimSolido) {
        drawLine(
            cor.copy(alpha = cor.alpha * ALFA_DO_FIO_TRACEJADO),
            Offset(fimSolido, y),
            Offset(fimTracejado, y),
            espessura,
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(TRACO_DO_FIO.toPx(), VAO_DO_FIO.toPx())),
        )
    }
}

@Composable
private fun MarcaDeNovidade(modifier: Modifier = Modifier) {
    val luz = Obsidian.accent
    Box(
        modifier = modifier.size(13.dp).clip(CircleShape).background(Obsidian.void),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(9.dp)) {
            drawPath(estrelaDeQuatroPontas(center, size.minDimension / 2f), luz)
        }
    }
}

@Composable
private fun EstrelaDaRail(
    rotulo: String?,
    nomeAcessivel: String?,
    aberta: Boolean,
    aoTocar: () -> Unit,
    novidade: Boolean = false,
    silenciada: Boolean = false,
    apagada: Boolean = false,
    nascendo: Boolean = false,
    aoFormar: () -> Unit = {},
    conteudo: @Composable () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val hovered by interaction.collectIsHoveredAsState()
    val reduzir = LocalReduceMotion.current
    val formando = nascendo && !reduzir
    LaunchedEffect(nascendo, reduzir) {
        if (!nascendo) return@LaunchedEffect
        if (!reduzir) delay(TETO_DA_FORMACAO_MS)
        aoFormar()
    }
    val aceso by animateFloatAsState(
        if (formando) 1f else 0f,
        when {
            reduzir -> snap()
            formando -> tween(ENTRADA_DO_CARTAO_MS, easing = EaseOutStd)
            else -> tween(SAIDA_DO_CARTAO_MS)
        },
        label = "cartaoAceso",
    )
    val presenca by animateFloatAsState(
        if (formando) 0f else 1f,
        if (reduzir) snap() else tween(ENTRADA_DO_CARTAO_MS, easing = EaseOutStd),
        label = "estrelaPresente",
    )
    val veu by animateFloatAsState(
        if (hovered) 1f else 0f,
        if (reduzir) snap() else tween(VEU_MS),
        label = "veuDaEstrela",
    )
    val formaDoCartao = RoundedCornerShape(CANTO_DO_CARTAO)
    val formaDaEstrela = RoundedCornerShape(CANTO_DA_ESTRELA)
    Box(Modifier.size(LADO_DO_CARTAO), contentAlignment = Alignment.Center) {
        if (aceso > 0f) {
            Box(
                Modifier
                    .matchParentSize()
                    .graphicsLayer {
                        alpha = aceso
                        val escala = if (formando) ESCALA_INICIAL + (1f - ESCALA_INICIAL) * aceso else 1f
                        scaleX = escala
                        scaleY = escala
                    }
                    .background(Obsidian.overlay, formaDoCartao)
                    .border(1.dp, Obsidian.accent.copy(alpha = 0.55f), formaDoCartao),
            )
        }
        if (formando) {
            AnimacaoDeArtista(
                arquivo = "constelacao",
                vez = 1,
                luz = Obsidian.accent,
                fundo = Obsidian.overlay,
                cores = ::claroViraFundo,
                quadros = 0..QUADRO_DA_CONSTELACAO_FORMADA,
                modifier = Modifier.size(LADO_DO_DESENHO),
                aoTerminar = aoFormar,
            )
        }
        Box(
            modifier = Modifier
                .size(LADO_DA_ESTRELA)
                .graphicsLayer {
                    alpha = presenca
                    val escala = ESCALA_INICIAL + (1f - ESCALA_INICIAL) * presenca
                    scaleX = escala
                    scaleY = escala
                }
                .clickScale(interaction, formaDoFoco = formaDaEstrela)
                .clip(formaDaEstrela)
                .background(
                    when {
                        aberta -> Obsidian.hover
                        apagada && !hovered -> Obsidian.base
                        else -> Obsidian.raised
                    },
                )
                .bordaNoAltoContraste(formaDaEstrela)
                .drawWithContent {
                    drawContent()
                    if (veu > 0f) drawRect(Color.White.copy(alpha = ALFA_DO_VEU * veu))
                }
                .hoverable(interaction)
                .clickable(interactionSource = interaction, indication = null, onClick = aoTocar)
                .semantics { if (nomeAcessivel != null) contentDescription = nomeAcessivel },
            contentAlignment = Alignment.Center,
        ) {
            Box(
                Modifier.matchParentSize().then(if (silenciada) Modifier.alpha(ALFA_SILENCIADA) else Modifier),
                contentAlignment = Alignment.Center,
            ) {
                conteudo()
            }
        }
        if (novidade && !silenciada && !formando) {
            MarcaDeNovidade(Modifier.align(Alignment.TopEnd).offset(x = (-1).dp, y = 1.dp))
        }
        BalaoAoPassar(hovered, rotulo)
    }
}

@Composable
private fun BalaoAoPassar(hovered: Boolean, rotulo: String?) {
    var balaoAberto by remember { mutableStateOf(false) }
    LaunchedEffect(hovered) {
        if (!hovered) {
            balaoAberto = false
        } else {
            delay(ATRASO_DO_BALAO_MS)
            balaoAberto = true
        }
    }
    if (rotulo != null && balaoAberto) {
        val margem = with(LocalDensity.current) { 10.dp.roundToPx() }
        Popup(popupPositionProvider = remember(margem) { BalaoDaRail(margem) }) {
            BalaoDoNome(rotulo)
        }
    }
}

private val LARGURA_DO_FIO_DA_CASA = 14.dp
private val LADO_DO_CARTAO = 42.dp
private val LADO_DA_ESTRELA = 34.dp
private val LADO_DO_DESENHO = 38.dp
private val CANTO_DO_CARTAO = 10.dp
private val CANTO_DA_ESTRELA = 8.dp
private val TRACO_DO_FIO = 3.dp
private val VAO_DO_FIO = 4.dp
private const val ALFA_DO_FIO_TRACEJADO = 0.7f
private const val ALFA_SILENCIADA = 0.45f
private const val ALFA_DO_VEU = 0.07f
private const val VEU_MS = 140
private const val ESCALA_INICIAL = 0.9f
private const val ENTRADA_DO_CARTAO_MS = 200
private const val SAIDA_DO_CARTAO_MS = 150
private const val TETO_DA_FORMACAO_MS = 4_000L
private const val QUADRO_DA_CONSTELACAO_FORMADA = 59

private const val ATRASO_DO_BALAO_MS = 90L
private const val ENTRADA_DO_BALAO_MS = 120

private class BalaoDaRail(private val margem: Int) : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset = IntOffset(
        x = (anchorBounds.left + anchorBounds.width / 2 - popupContentSize.width / 2)
            .coerceAtMost(windowSize.width - popupContentSize.width).coerceAtLeast(0),
        y = (anchorBounds.bottom + margem).coerceAtMost(windowSize.height - popupContentSize.height).coerceAtLeast(0),
    )
}

@Composable
private fun BalaoDoNome(nome: String) {
    val reduzir = LocalReduceMotion.current
    val entrada = remember { Animatable(if (reduzir) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (!reduzir) entrada.animateTo(1f, tween(ENTRADA_DO_BALAO_MS, easing = EaseOutStd))
    }
    val desliza = with(LocalDensity.current) { 6.dp.toPx() }
    val forma = RoundedCornerShape(8.dp)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.graphicsLayer {
            alpha = entrada.value
            translationY = -(1f - entrada.value) * desliza
        },
    ) {
        Canvas(Modifier.size(width = 10.dp, height = 5.dp)) {
            drawPath(
                Path().apply {
                    moveTo(0f, size.height)
                    lineTo(size.width / 2f, 0f)
                    lineTo(size.width, size.height)
                    close()
                },
                Obsidian.overlay,
            )
        }
        Text(
            nome,
            style = TextStyle(color = Obsidian.text1, fontSize = 12.5.sp),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .widthIn(max = 220.dp)
                .clip(forma)
                .background(Obsidian.overlay)
                .border(1.dp, Obsidian.borderDim, forma)
                .padding(horizontal = 10.dp, vertical = 6.dp),
        )
    }
}

@Composable
private fun RailItem(
    active: Boolean,
    onClick: () -> Unit,
    rotulo: String? = null,
    nomeAcessivel: String? = rotulo,
    content: @Composable () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val hovered by interaction.collectIsHoveredAsState()
    val shape = RoundedCornerShape(8.dp)
    val bg by animateColorAsState(
        when {
            active -> Obsidian.overlay
            hovered -> Obsidian.hover
            else -> Obsidian.raised
        },
        tween(140),
    )
    val borderColor by animateColorAsState(
        bordaDoItem(Obsidian.accent.copy(alpha = 0.55f).takeIf { active }, hovered),
        tween(140),
    )
    Box(
        modifier = Modifier
            .size(TAMANHO_DO_ITEM)
            .clickScale(interaction)
            .clip(shape)
            .background(bg)
            .border(1.dp, borderColor, shape)
            .hoverable(interaction)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .semantics { if (nomeAcessivel != null) contentDescription = nomeAcessivel },
        contentAlignment = Alignment.Center,
    ) {
        content()
        BalaoAoPassar(hovered, rotulo)
    }
}

@Composable
private fun BotaoDaFaixa(
    icone: ImageVector,
    rotulo: String,
    aceso: Boolean = false,
    onClick: () -> Unit,
) {
    val src = remember { MutableInteractionSource() }
    val hov by src.collectIsHoveredAsState()
    val forma = RoundedCornerShape(8.dp)
    val fundo by animateColorAsState(
        when {
            aceso -> Obsidian.accent.copy(alpha = 0.14f)
            hov -> Obsidian.hover
            else -> Color.Transparent
        },
        tween(120),
    )
    val cor by animateColorAsState(
        when {
            aceso -> Obsidian.accent
            hov -> Obsidian.text1
            else -> Obsidian.text3
        },
        tween(120),
    )
    Box(
        Modifier
            .size(30.dp)
            .clickScale(src, pressedScale = 0.92f, formaDoFoco = forma)
            .clip(forma)
            .background(fundo)
            .hoverable(src)
            .clickable(interactionSource = src, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        LIcon(icone, tint = cor, size = 15.dp, rotulo = rotulo)
    }
}

@Composable
internal fun FaixaDaConstelacao(
    nome: String,
    membros: Int,
    online: Int,
    membrosAbertos: Boolean,
    onToggleMembros: () -> Unit,
    onConvidar: () -> Unit,
    podeConfigurar: Boolean,
    onAbrirConfig: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(start = 14.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                nome,
                style = TextStyle(color = Obsidian.text1, fontSize = 15.sp, fontFamily = DmSerif),
                maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(3.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                StatusDot(UserStatus.ONLINE, size = 8.dp)
                Spacer(Modifier.width(5.dp))
                Text(
                    "$online/$membros " + (if (membros == 1) "membro" else "membros") + " online",
                    style = TextStyle(color = Obsidian.text3, fontSize = 10.sp),
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Spacer(Modifier.width(8.dp))
        AcoesDaFaixa(
            membrosAbertos = membrosAbertos,
            podeConfigurar = podeConfigurar,
            onConvidar = onConvidar,
            onToggleMembros = onToggleMembros,
            onAbrirConfig = onAbrirConfig,
        )
    }
}

@Composable
private fun AcoesDaFaixa(
    membrosAbertos: Boolean,
    podeConfigurar: Boolean,
    onConvidar: () -> Unit,
    onToggleMembros: () -> Unit,
    onAbrirConfig: () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        BotaoDaFaixa(Lucide.UserPlus, rotulo = "convidar pessoas", onClick = onConvidar)
        Spacer(Modifier.width(2.dp))
        BotaoDaFaixa(
            Lucide.Users,
            rotulo = if (membrosAbertos) "ocultar membros" else "mostrar membros",
            aceso = membrosAbertos,
            onClick = onToggleMembros,
        )
        if (podeConfigurar) {
            Spacer(Modifier.width(2.dp))
            BotaoDaFaixa(Lucide.Settings, rotulo = "configurações da constelação", onClick = onAbrirConfig)
        }
    }
}

@Composable
internal fun ServerHeaderBanner(srv: ServerDto) {
    val forma = RoundedCornerShape(10.dp)
    Box(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 8.dp)
            .aspectRatio(ServerBannerAspect)
            .clip(forma)
            .bordaNoAltoContraste(forma),
    ) {
        if (!srv.bannerUrl.isNullOrBlank()) {
            ProfileBanner(
                css = null,
                imageUrl = srv.bannerUrl,
                positionY = srv.bannerPositionY,
                scale = srv.bannerScale,
                fallback = Obsidian.overlay,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Obsidian.overlay, Obsidian.raised))))
        }
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(
                    0f to Color.Transparent,
                    0.5f to Color.Transparent,
                    1f to Obsidian.void.copy(alpha = 0.85f),
                ),
            ),
        )
    }
}
