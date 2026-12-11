package app.astra.desktop.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.dp
import app.astra.desktop.AvisosNaTela
import app.astra.desktop.EscopoSupervisionado
import app.astra.desktop.ModoTransmissao
import app.astra.desktop.VozNaBandeja
import app.astra.desktop.auth.Session
import app.astra.desktop.auth.SessionStore
import app.astra.desktop.net.DesktopSocket
import app.astra.desktop.prefs.AvisosDaConta
import app.astra.desktop.prefs.DesktopPrefs
import app.astra.desktop.prefs.TemaDaConta
import app.astra.desktop.shell.CacheDeConversas
import app.astra.desktop.shell.ChatTarget
import app.astra.desktop.shell.ChatVm
import app.astra.desktop.shell.PreCarregadorDeImagens
import app.astra.desktop.shell.Selection
import app.astra.desktop.shell.ShellVm
import app.astra.desktop.ui.theme.EaseOutStd
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.voice.LeituraDoCaminho
import app.astra.desktop.voice.Sfx
import app.astra.desktop.voice.VoiceSession
import app.astra.desktop.xp.MissoesStore
import app.astra.desktop.xp.XpStore
import app.astra.mobile.core.network.BotPersonaApi
import app.astra.mobile.core.network.ChannelApi
import app.astra.mobile.core.network.DmApi
import app.astra.mobile.core.network.FriendApi
import app.astra.mobile.core.network.InviteApi
import app.astra.mobile.core.network.NotificationApi
import app.astra.mobile.core.network.ServerApi
import app.astra.mobile.core.network.UploadApi
import app.astra.mobile.core.network.UserApi
import app.astra.mobile.core.network.VoiceApi
import app.astra.mobile.core.network.dto.ChannelActivityEventDto
import app.astra.mobile.core.network.dto.DmMessageDto
import app.astra.mobile.core.network.dto.ServerDto
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.koin.core.context.GlobalContext

@Composable
fun ShellScreen(
    session: Session,
    windowInactive: () -> Boolean,
    notify: (String, String) -> Unit,
    aoPedirJanela: () -> Unit,
    onLogout: () -> Unit,
    searchOpen: Boolean = false,
    onCloseSearch: () -> Unit = {},
    notifOpen: Boolean = false,
    sinoAteABorda: () -> Float = { Float.NaN },
    onCloseNotif: () -> Unit = {},
    desejosOpen: Boolean = false,
    onCloseDesejos: () -> Unit = {},
    missoesOpen: Boolean = false,
    onAbrirMissoes: () -> Unit = {},
    onCloseMissoes: () -> Unit = {},
    onNotifUnread: (Int) -> Unit = {},
    faixaDoCabecalho: FaixaDoCabecalho? = null,
) {
    val koin = GlobalContext.get()
    val escopoDaTela = rememberCoroutineScope()
    val scope = remember(escopoDaTela) { EscopoSupervisionado.sob(escopoDaTela) }
    val socket = remember { koin.get<DesktopSocket>() }
    val prefs = remember { koin.get<DesktopPrefs>() }
    val prefState by prefs.state.collectAsState()
    val vm = remember {
        ShellVm(
            scope, koin.get<ServerApi>(), koin.get<ChannelApi>(), koin.get<UserApi>(), koin.get<DmApi>(), koin.get<VoiceApi>(),
            koin.get<NotificationApi>(), koin.get<InviteApi>(), koin.get<SessionStore>(), socket, koin.get<Json>(), session.userId,
            koin.get<AvisosDaConta>(), koin.get<BotPersonaApi>(),
            PreCarregadorDeImagens(koin.get<ServerApi>(), koin.get<FriendApi>()),
        )
    }
    val state by vm.state.collectAsState()
    val voice = remember { VoiceSession(scope, koin) }
    DisposableEffect(voice) {
        VozNaBandeja.assumir(voice)
        onDispose { VozNaBandeja.largar(voice); voice.encerrar() }
    }
    remember(voice) { vm.voiceSession = voice }
    var settingsOpen by remember { mutableStateOf(false) }
    var settingsTab by remember { mutableStateOf(SettingsTab.ACCOUNT) }
    var serverSettingsOpen by remember { mutableStateOf(false) }
    var convidarPelaFaixa by remember { mutableStateOf<ServerDto?>(null) }
    var paletteOpen by remember { mutableStateOf(false) }
    val rootFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { rootFocus.requestFocus() } }
    var rascunhoDoDesejo by remember { mutableStateOf("") }
    var campoDoDesejoComFoco by remember { mutableStateOf(false) }
    LaunchedEffect(desejosOpen) {
        if (!desejosOpen && campoDoDesejoComFoco) runCatching { rootFocus.requestFocus() }
    }

    LaunchedEffect(Unit) { socket.connect() }

    LaunchedEffect(Unit) {
        val xp = koin.get<XpStore>()
        xp.limpar()
        xp.ouvir(scope)
        vm.esperarACasca()
        xp.recarregar()
    }

    LaunchedEffect(Unit) {
        val missoes = koin.get<MissoesStore>()
        missoes.limpar()
        missoes.iniciar(scope)
        vm.esperarACasca()
        missoes.recarregar()
    }

    if (RoteiroDeFluidez.ligado) LaunchedEffect(Unit) { rodarRoteiroDeFluidez(vm) }

    val sessionStore = remember { koin.get<SessionStore>() }

    val chaveDaEstreia = remember(session.userId) { chaveDoTour(session.userId) }
    suspend fun dicaUmaVez(marco: Marco, quando: Boolean) {
        if (!quando || Tour.ativo) return
        if (sessionStore.uiPref(chaveDaEstreia) != "1") return
        val chave = chaveDaDica(marco, session.userId)
        if (sessionStore.uiPref(chave) == "1") return
        kotlinx.coroutines.delay(700)
        if (Tour.ativo) return
        Tour.dica(marco) { sessionStore.setUiPref(chave, "1") }
    }
    LaunchedEffect(Unit) {
        if (sessionStore.uiPref(chaveDaEstreia) == "1") return@LaunchedEffect
        kotlinx.coroutines.delay(700)
        Tour.estreia { sessionStore.setUiPref(chaveDaEstreia, "1") }
    }
    LaunchedEffect(state.unread.isNotEmpty()) {
        dicaUmaVez(Marco.SINO, state.unread.isNotEmpty())
    }
    LaunchedEffect(state.servers.size >= 3) {
        dicaUmaVez(Marco.BUSCA, state.servers.size >= 3)
    }

    state.penalidade?.let { p ->
        val onde = p.constelacao?.let { " de $it" } ?: ""
        Confirmacao(
            titulo = if (p.tipo == "banido") "você foi banido$onde" else "você foi removido$onde",
            consequencia = when {
                !p.motivo.isNullOrBlank() -> "motivo: ${p.motivo}"
                p.tipo == "banido" -> "não há como entrar de novo enquanto o banimento valer."
                else -> "você pode entrar de novo se receber um convite."
            },
            acao = "entendi",
            cancelar = null,
            perigo = false,
            aoConfirmar = { vm.dispensarPenalidade() },
            aoFechar = { vm.dispensarPenalidade() },
        )
    }

    var notifRefresh by remember { mutableStateOf(0) }
    var notifCount by remember { mutableStateOf(0) }
    LaunchedEffect(notifRefresh) {
        vm.esperarACasca()
        while (true) {
            val c = runCatching { koin.get<NotificationApi>().unread().data?.count }.getOrNull() ?: 0
            notifCount = c
            onNotifUnread(c)
            delay(120_000)
        }
    }
    val json = remember { koin.get<Json>() }
    val avisosDaConta = remember { koin.get<AvisosDaConta>() }
    LaunchedEffect(Unit) {
        vm.esperarACasca()
        avisosDaConta.carregar()
    }
    LaunchedEffect(Unit) {
        socket.notification.collect { raw ->
            notifCount += 1
            onNotifUnread(notifCount)
            val silencioso = runCatching {
                json.parseToJsonElement(raw).jsonObject["silent"]?.jsonPrimitive?.boolean
            }.getOrNull() ?: false
            val calado = silencioso || avisosDaConta.devoCalar(vm.state.value.me?.effectiveStatus)
            if (!calado && prefs.state.value.somDeAviso && !ModoTransmissao.ativo.value) {
                Sfx.aviso()
            }
            if (!calado) AvisosDoPet.mensagemNova()
        }
    }

    fun avisoDeTeste() {
        if (prefs.state.value.avisoDiscreto || ModoTransmissao.ativo.value) {
            notify("Astra", "Se você está lendo isto, os avisos funcionam.")
            return
        }
        val eu = state.me
        AvisosNaTela.mostrar(
            quem = eu?.displayName ?: eu?.username ?: "Astra",
            onde = "teste",
            trecho = "Se você está lendo isto, os avisos funcionam.",
            avatarUrl = eu?.avatarUrl,
        )
    }

    val temaDaConta = remember { koin.get<TemaDaConta>() }
    LaunchedEffect(Unit) { temaDaConta.sincronizar() }
    LaunchedEffect(Unit) {
        launch {
            socket.newDm.collect { raw ->
                if (!windowInactive() || !prefs.state.value.notifyDms) return@collect
                if (avisosDaConta.devoCalar(vm.state.value.me?.effectiveStatus)) return@collect
                val msg = runCatching { json.decodeFromString<DmMessageDto>(raw) }.getOrNull() ?: return@collect
                if (msg.senderId == session.userId) return@collect
                if (vm.state.value.dms.any { it.id == msg.conversationId && it.muted }) return@collect
                if (prefs.state.value.avisoDiscreto || ModoTransmissao.ativo.value) {
                    notify("Astra", "sussurro novo")
                    return@collect
                }
                val name = msg.author?.displayName ?: msg.author?.username ?: "alguém"
                AvisosNaTela.mostrar(
                    quem = name,
                    onde = "",
                    trecho = msg.content.ifBlank { "enviou um anexo" }.take(140),
                    avatarUrl = msg.author?.avatarUrl,
                    conversa = msg.conversationId,
                    abrir = {
                        aoPedirJanela()
                        vm.select(Selection.Dms)
                        vm.openChat(ChatTarget.Dm(msg.conversationId, name))
                    },
                )
            }
        }
        launch {
            socket.channelActivity.collect { raw ->
                if (!windowInactive() || !prefs.state.value.notifyChannels) return@collect
                if (avisosDaConta.devoCalar(vm.state.value.me?.effectiveStatus)) return@collect
                val ev = runCatching { json.decodeFromString<ChannelActivityEventDto>(raw) }.getOrNull() ?: return@collect
                val estado = vm.state.value
                val ch = estado.servers.flatMap { it.channels }.find { it.id == ev.channelId } ?: return@collect
                if (estado.orbitaSilenciada(ev.channelId)) return@collect
                if (prefs.state.value.avisoDiscreto || ModoTransmissao.ativo.value) {
                    notify("Astra", "mensagem numa constelação")
                    return@collect
                }
                val quem = ev.authorName
                if (quem == null) {
                    notify("#${ch.name}", "nova mensagem")
                    return@collect
                }
                AvisosNaTela.mostrar(
                    quem = quem,
                    onde = listOfNotNull("#${ev.channelName ?: ch.name}", ev.serverName).joinToString(" · "),
                    trecho = ev.preview.orEmpty().ifBlank { "enviou um anexo" },
                    avatarUrl = ev.authorAvatar,
                    conversa = ev.channelId,
                    abrir = {
                        aoPedirJanela()
                        estado.servers.firstOrNull { s -> s.channels.any { it.id == ev.channelId } }
                            ?.let { vm.select(Selection.Server(it.id)) }
                        vm.openChat(ChatTarget.Channel(ev.channelId, ch.name))
                    },
                )
            }
        }
    }

    val chat = state.chat
    val cacheDeConversas = remember { CacheDeConversas() }
    val createChatVm = remember {
        { target: ChatTarget ->
            ChatVm(
                scope, target,
                koin.get<ChannelApi>(), koin.get<DmApi>(), koin.get<UploadApi>(),
                socket, koin.get<Json>(), session.userId,
                cache = cacheDeConversas,
                primeiraPagina = vm.primeiraPagina,
                myProfile = { vm.state.value.me },
            )
        }
    }

    val emSegundoPlano = !LocalWindowActive.current
    val cores = remember(state.members) { coresDeCargo(state.members) }
    val acoesDoPerfil = remember(vm) {
        AcoesDoPerfil(
            chamar = vm::chamarNoSussurro,
            editarPerfil = { settingsTab = SettingsTab.PROFILE; settingsOpen = true },
            abrirNaColuna = vm::abrirNaColuna,
        )
    }
    CompositionLocalProvider(
        LocalReduceMotion provides (prefState.reduceMotionEff || emSegundoPlano),
        LocalRenderPrefs provides RenderPrefs(prefState.auroraQuality.octaves),
        LocalMinhaConta provides MinhaConta(session.userId, state.me?.username),
        LocalCoresDeCargo provides cores,
        LocalAcoesDoPerfil provides acoesDoPerfil,
        LocalMinhasConstelacoes provides state.servers,
    ) {
    Box(
        Modifier
            .fillMaxSize()
            .focusRequester(rootFocus)
            .focusable()
            .onPreviewKeyEvent { e ->
                when {
                    e.type != KeyEventType.KeyDown -> false
                    e.isCtrlPressed && e.key == Key.K -> { paletteOpen = true; true }
                    e.key == Key.Escape && notifOpen -> { onCloseNotif(); true }
                    e.key == Key.Escape && missoesOpen -> { onCloseMissoes(); true }
                    e.key == Key.Escape && desejosOpen -> { onCloseDesejos(); true }
                    else -> false
                }
            }
            .onKeyEvent { e ->
                if (e.type == KeyEventType.KeyDown && e.key == Key.Escape && state.pessoaNaColuna != null) {
                    vm.fecharNaColuna()
                    true
                } else {
                    false
                }
            },
    ) {
        val onbStore = remember { GlobalContext.get().get<SessionStore>() }
        var checklistActive by remember(session.userId) {
            mutableStateOf(onbStore.uiPref("checklist:${session.userId}") == "1")
        }
        LaunchedEffect(checklistActive, state.servers.size, state.dms.size) {
            if (checklistActive && state.servers.isNotEmpty() && state.dms.isNotEmpty()) {
                onbStore.setUiPref("checklist:${session.userId}", "0")
                checklistActive = false
            }
        }
        var avisoDeDesenhoDispensado by remember { mutableStateOf(false) }
        val avisarDoDesenho = DesenhoDaJanela.peloProcessador && !avisoDeDesenhoDispensado
        val firstSteps: (@Composable () -> Unit)? = if (checklistActive || avisarDoDesenho) {
            {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (avisarDoDesenho) {
                        AvisoDeDesenhoPeloProcessador(aoDispensar = { avisoDeDesenhoDispensado = true })
                    }
                    if (checklistActive) {
                        FirstStepsCard(
                            hasServer = state.servers.isNotEmpty(),
                            hasDm = state.dms.isNotEmpty(),
                            hasAvatar = !state.me?.avatarUrl.isNullOrBlank(),
                            onDismiss = {
                                onbStore.setUiPref("checklist:${session.userId}", "0")
                                checklistActive = false
                            },
                        )
                    }
                }
            }
        } else {
            null
        }

        val shellCoberto = settingsOpen || serverSettingsOpen
        val shellVisivel = animateFloatAsState(
            if (shellCoberto) 0f else 1f,
            tween(160),
            label = "shellVisivel",
        )
        CompositionLocalProvider(
            LocalReduceMotion provides (prefState.reduceMotionEff || emSegundoPlano || shellCoberto),
        ) {
        Box(
            Modifier
                .graphicsLayer { alpha = shellVisivel.value }
                .drawWithContent { if (shellVisivel.value > 0.001f) drawContent() },
        ) {
        Box(
            Modifier
                .fillMaxSize()
                .padding(RESPIRO_DA_JANELA)
                .clip(FORMA_DO_SHELL)
                .bordaNoAltoContraste(FORMA_DO_SHELL),
        ) {
        Row(Modifier.fillMaxSize()) {
        val podeConfigurar: (String) -> Boolean = { id ->
            (state.selection as? Selection.Server)?.id == id &&
                state.myPerms?.let { it.isOwner || it.isAdmin || "MANAGE_SERVER" in it.permissions } == true
        }
        val podeGerenciarOrbitas: (String) -> Boolean = { id ->
            (state.selection as? Selection.Server)?.id == id &&
                state.myPerms?.let { it.isOwner || it.isAdmin || "MANAGE_CHANNELS" in it.permissions } == true
        }
        val abrirConfigDaConstelacao: (String) -> Unit = { id ->
            vm.select(Selection.Server(id))
            serverSettingsOpen = true
        }
        LaunchedEffect(state.unread) { PulsosJaDados.esquecerOsLidos(state.unread) }
        DisposableEffect(faixaDoCabecalho) {
            val publicada: @Composable () -> Unit = {
                val faixaVisivel by remember { derivedStateOf { shellVisivel.value > 0.001f } }
                if (faixaVisivel) {
                    val constelacoesComNovidade = remember(state.servers, state.unread, state.mutedServers, state.mutedChannels) {
                        state.servers
                            .filter { s ->
                                s.id !in state.mutedServers &&
                                    s.channels.any { it.id in state.unread && it.id !in state.mutedChannels }
                            }
                            .mapTo(HashSet()) { it.id }
                    }
                    Box(Modifier.graphicsLayer { alpha = shellVisivel.value }) {
                        Rail(
                            servers = state.servers,
                            selection = state.selection,
                            myId = session.userId,
                            mutedServers = state.mutedServers,
                            sussurroNaoLido = state.dms.any { it.id in state.unread },
                            constelacoesComNovidade = constelacoesComNovidade,
                            carregado = !state.loading && state.error == null,
                            canManageSelected = podeConfigurar,
                            onOpenServerSettings = abrirConfigDaConstelacao,
                            onSelect = vm::select,
                            onLeaveServer = vm::leaveServer,
                            onDeleteServer = vm::deleteServer,
                            onCreateServer = vm::createServer,
                            onToggleServerMute = vm::toggleServerMute,
                            onMarkServerRead = vm::markServerRead,
                            onAddMember = vm::addMember,
                            onJoinInvite = vm::joinByInvite,
                        )
                    }
                }
            }
            faixaDoCabecalho?.conteudo = publicada
            onDispose {
                if (faixaDoCabecalho?.conteudo === publicada) faixaDoCabecalho.conteudo = null
            }
        }
        Column(Modifier.larguraDaColunaDasOrbitas().fillMaxHeight()) {
        Row(Modifier.weight(1f)) {
        Sidebar(
            selection = state.selection,
            servers = state.servers,
            dms = state.dms,
            activeChatId = chat?.id ?: state.voiceChannel?.id,
            unread = state.unread,
            unreadCounts = state.unreadCounts,
            dmTyping = state.dmTyping,
            dmPresence = state.dmPresence,
            loading = state.loading,
            members = state.members,
            voicePresence = state.voicePresence,
            memberPresence = state.memberPresence,
            myId = session.userId,
            onConvidar = { convidarPelaFaixa = it },
            myVoiceChannelId = voice.joined?.id,
            onOpenChat = vm::openChat,
            onOpenVoice = vm::openVoice,
            onToggleMute = vm::toggleDmMute,
            onMarkRead = vm::markDmRead,
            onCloseDm = vm::closeDm,
            friendsOpen = state.friendsOpen,
            onOpenFriends = vm::openFriends,
            onCreateChannel = vm::createChannel,
            onCreateCategory = vm::createCategory,
            onRenameCategory = vm::renameCategory,
            onDeleteCategory = vm::deleteCategory,
            onReorderChannels = vm::reorderChannel,
            onMoveChannelToCategory = vm::moveChannelToCategory,
            onReorderCategories = vm::reorderCategories,
            onRenameChannel = vm::renameChannel,
            onDeleteChannel = vm::deleteChannel,
            onMarkChannelRead = vm::markChannelRead,
            silenciada = remember(vm) { { id: String -> vm.state.value.orbitaSilenciada(id) } },
            onToggleChannelMute = vm::toggleChannelMute,
            onToggleChannelBot = vm::setChannelBot,
            onToggleChannelKeepBot = vm::setChannelKeepBot,
            onToggleCatBot = vm::setCategoryBot,
            membersOpen = state.membersOpen,
            onToggleMembers = vm::toggleMembers,
            canManageSelected = podeConfigurar,
            podeGerenciarOrbitas = podeGerenciarOrbitas,
            onOpenServerSettings = abrirConfigDaConstelacao,
            visibilidade = remember(vm) {
                QuemVeAOrbita(
                    ler = vm::carregarVisibilidade,
                    cargos = vm::loadRoles,
                    salvar = vm::salvarVisibilidade,
                )
            },
            firstSteps = firstSteps,
        )
        }
        Spacer(Modifier.height(ALTURA_DO_RODAPE))
        }
        Stage(
            state.selectedServer,
            chat = chat,
            voiceChannel = state.voiceChannel,
            call = voice.callFor(state.voiceChannel),
            mudo = voice.mudo,
            aoAlternarMudo = voice::alternarMudo,
            ensurdecido = voice.ensurdecido,
            aoAlternarEnsurdecer = voice::alternarEnsurdecer,
            voicePresence = state.voiceChannel?.let { state.voicePresence[it.id] }.orEmpty(),
            onJoinVoice = { state.voiceChannel?.let { voice.join(it); vm.announceVoiceJoin(it.id) } },
            onLeaveVoice = {
                if (voice.emSussurro) vm.desligarSussurro() else { voice.leave(); vm.leaveVoice() }
            },
            onLigarSussurro = { alvo, video ->
                val foto = state.dms.find { it.id == alvo.id }?.otherUser?.avatarUrl
                vm.ligarNoSussurro(alvo.id, alvo.title, foto, video)
            },
            botDoOutroLado = (chat as? ChatTarget.Dm)?.let { alvo ->
                state.dms.find { it.id == alvo.id }?.otherUser?.username == USUARIO_DA_BOT
            } == true,
            fonteDoSussurro = (chat as? ChatTarget.Dm)?.let { alvo ->
                state.dms.find { it.id == alvo.id }?.otherUser?.displayFont
            },
            createChatVm = createChatVm,
            jaTemNaMemoria = { cacheDeConversas.ler(it) != null },
            members = state.members,
            me = state.me,
            loading = state.loading,
            error = state.error,
            onRetry = vm::load,
            onStartDm = vm::startDm,
            showDiscover = state.selection is Selection.Discover,
            onDiscoverJoined = vm::refreshServersAndSelect,
            joinedServerIds = remember(state.servers) { state.servers.map { it.id }.toSet() },
            showFriends = state.selection is Selection.Dms && state.friendsOpen,
            leiturasAoEntrar = state.leiturasAoEntrar,
            modifier = Modifier.weight(1f),
        )
        val listaAberta = state.selection is Selection.Server && state.membersOpen
        val rolagemDosMembros = remember(state.selectedServer?.id) { LazyListState() }
        ColunaDaDireita(
            visivel = listaAberta || state.pessoaNaColuna != null,
            comLista = listaAberta,
            pessoa = state.pessoaNaColuna,
            saiuDaConstelacao = state.selection !is Selection.Server,
            lista = {
                MembersPanel(
                    members = state.members,
                    presence = state.memberPresence,
                    atividade = state.memberActivity,
                    myId = session.userId,
                    serverId = state.selectedServer?.id,
                    isOwner = state.selectedServer?.ownerId == session.userId,
                    onStartDm = vm::startDm,
                    onKick = { uid -> state.selectedServer?.id?.let { vm.kickMember(it, uid) } },
                    onBan = { uid -> state.selectedServer?.id?.let { vm.banMember(it, uid) } },
                    rolagem = rolagemDosMembros,
                )
            },
            cartao = { pessoa, comLista ->
                PerfilNaColuna(
                    pessoa = pessoa,
                    isMe = pessoa.userId == session.userId,
                    comLista = comLista,
                    aoFechar = vm::fecharNaColuna,
                    onStartDm = vm::startDm,
                )
            },
        )
        }
        val chamadaViva = voice.call
        val caminhoDaChamada by produceState<LeituraDoCaminho?>(null, chamadaViva) {
            value = null
            chamadaViva?.caminhoDaVoz?.collect { value = it }
        }
        UserFooter(
            me = state.me,
            fallbackName = session.displayName,
            onEdited = vm::refreshMe,
            onOpenSettings = { t -> settingsTab = t; settingsOpen = true },
            onAbrirJornada = onAbrirMissoes,
            onLogout = onLogout,
            mudo = voice.mudo,
            ensurdecido = voice.ensurdecido,
            onAlternarMudo = voice::alternarMudo,
            onAlternarEnsurdecer = voice::alternarEnsurdecer,
            caminho = { caminhoDaChamada },
            modifier = Modifier
                .align(Alignment.BottomStart)
                .larguraDaColunaDasOrbitas()
                .height(ALTURA_DO_RODAPE)
                .marcoDoTour(Marco.VOZ),
        )
        }
        }
        }

        PetDoAstra(
            ligado = prefs.state.value.petOn,
            petId = prefs.state.value.petTipo,
            pelagem = prefs.state.value.petPelagem,
            nome = prefs.state.value.petNome,
            noCampo = prefs.state.value.petNoCampo,
            aoMudarDeLugar = prefs::setPetNoCampo,
        )

        val cfgServer = state.selectedServer
        AnimatedVisibility(
            visible = serverSettingsOpen && cfgServer != null,
            enter = fadeIn(tween(180)) + scaleIn(tween(180), initialScale = 0.98f),
            exit = fadeOut(tween(140)) + scaleOut(tween(140), targetScale = 0.98f),
        ) {
            val shown = remember(cfgServer) { cfgServer }
            shown?.let { srv ->
                ServerSettingsScreen(
                    server = srv,
                    isOwner = srv.ownerId == session.userId,
                    members = state.members,
                    myPermissions = remember(state.myPerms) { state.myPerms?.permissions.orEmpty().toSet() },
                    onClose = { serverSettingsOpen = false },
                    onSave = { body, cb -> vm.updateServer(srv.id, body, cb) },
                    onRegenerateInvite = { cb -> vm.regenerateInvite(srv.id, cb) },
                    onDelete = { serverSettingsOpen = false; vm.deleteServer(srv.id) },
                    onLeave = { serverSettingsOpen = false; vm.leaveServer(srv.id) },
                    onLoadRoles = { cb -> vm.loadRoles(srv.id, cb) },
                    onSaveRole = { id, body, cb -> vm.saveRole(srv.id, id, body, cb) },
                    onDeleteRole = { id, cb -> vm.deleteRole(srv.id, id, cb) },
                    onToggleMemberRole = { mid, rid, give, cb -> vm.setMemberRole(srv.id, mid, rid, give, cb) },
                    onLoadBans = { cb -> vm.loadBans(srv.id, cb) },
                    onUnban = { uid, cb -> vm.unbanUser(srv.id, uid, cb) },
                )
            }
        }

        AnimatedVisibility(
            visible = settingsOpen,
            enter = fadeIn(tween(180)) + scaleIn(tween(180), initialScale = 0.98f),
            exit = fadeOut(tween(140)) + scaleOut(tween(140), targetScale = 0.98f),
        ) {
            SettingsScreen(
                me = state.me,
                prefs = prefs,
                aparelhos = voice,
                initialTab = settingsTab,
                onClose = { settingsOpen = false },
                onProfileSaved = { vm.refreshMe() },
                aoSairDaConta = onLogout,
                onTestarNotificacao = { avisoDeTeste() },
            )
        }

        val reduzirNosOverlays = LocalReduceMotion.current
        AnimatedVisibility(
            visible = paletteOpen,
            enter = if (reduzirNosOverlays) EnterTransition.None else ENTRADA_DO_OVERLAY,
            exit = if (reduzirNosOverlays) ExitTransition.None else SAIDA_DO_OVERLAY,
        ) {
            CommandPalette(
                servers = state.servers,
                dms = state.dms,
                onClose = { paletteOpen = false },
                onOpenChannel = { sid, cid, name ->
                    vm.select(Selection.Server(sid))
                    vm.openChat(ChatTarget.Channel(cid, name))
                },
                onOpenDm = { cid, title ->
                    vm.select(Selection.Dms)
                    vm.openChat(ChatTarget.Dm(cid, title))
                },
            )
        }

        AnimatedVisibility(
            visible = searchOpen,
            enter = if (reduzirNosOverlays) EnterTransition.None else ENTRADA_DO_OVERLAY,
            exit = if (reduzirNosOverlays) ExitTransition.None else SAIDA_DO_OVERLAY,
        ) {
            SearchOverlay(
                currentServerId = state.selectedServer?.id,
                onClose = onCloseSearch,
                onOpenChannel = { sid, cid, name ->
                    vm.select(Selection.Server(sid))
                    vm.openChat(ChatTarget.Channel(cid, name))
                },
                onWhisper = { username, title -> vm.startDm(username, title) },
                onOpenDm = { convId, title ->
                    vm.select(Selection.Dms)
                    vm.openChat(ChatTarget.Dm(convId, title))
                },
            )
        }

        AnimatedVisibility(
            visible = notifOpen,
            enter = fadeIn(tween(120)) + scaleIn(tween(120), initialScale = 0.98f, transformOrigin = TransformOrigin(1f, 0f)),
            exit = fadeOut(tween(100)) + scaleOut(tween(100), targetScale = 0.98f, transformOrigin = TransformOrigin(1f, 0f)),
        ) {
            NotifPanel(
                sinoAteABorda = sinoAteABorda,
                onClose = onCloseNotif,
                onOpenChannel = { sid, cid, name ->
                    vm.select(Selection.Server(sid))
                    vm.openChat(ChatTarget.Channel(cid, name))
                },
                onOpenDm = { cid, title ->
                    vm.select(Selection.Dms)
                    vm.openChat(ChatTarget.Dm(cid, title))
                },
                onOpenServer = { sid -> vm.select(Selection.Server(sid)) },
                onAfterRead = { notifRefresh++ },
            )
        }

        AnimatedVisibility(
            visible = desejosOpen,
            enter = fadeIn(tween(120)) + scaleIn(tween(120), initialScale = 0.98f, transformOrigin = TransformOrigin(1f, 0f)),
            exit = fadeOut(tween(100)) + scaleOut(tween(100), targetScale = 0.98f, transformOrigin = TransformOrigin(1f, 0f)),
        ) {
            DesejosPanel(
                rascunho = rascunhoDoDesejo,
                aoMudarRascunho = { rascunhoDoDesejo = it },
                aoMudarFocoDoCampo = { campoDoDesejoComFoco = it },
                onClose = onCloseDesejos,
            )
        }

        AnimatedVisibility(
            visible = missoesOpen,
            enter = fadeIn(tween(140)) + scaleIn(tween(140), initialScale = 0.97f, transformOrigin = TransformOrigin(1f, 0f)),
            exit = fadeOut(tween(110)) + scaleOut(tween(110), targetScale = 0.97f, transformOrigin = TransformOrigin(1f, 0f)),
        ) {
            MissoesOverlay(me = state.me, onClose = onCloseMissoes)
        }

        convidarPelaFaixa?.let { alvo ->
            InvitePeopleDialog(
                serverName = alvo.name,
                inviteCode = alvo.inviteCode,
                onAdd = { username, onResult -> vm.addMember(alvo.id, username, onResult) },
                onClose = { convidarPelaFaixa = null },
            )
        }

        MissaoToaster()

        state.chamada?.let { c ->
            ChamadaScreen(c, onAtender = vm::atenderChamada, onRecusar = vm::recusarChamada)
        }

        TourNaTela(prefs)
    }
    }
}

internal const val USUARIO_DA_BOT = "astra_bot"

private val LARGURA_SIDEBAR = 260.dp
private val LARGURA_SIDEBAR_MAXIMA = 320.dp
private val ONDE_A_SIDEBAR_COMECA_A_CRESCER = 1280.dp
private const val CRESCIMENTO_DA_SIDEBAR = 0.15f
private val RESPIRO_DA_JANELA = 10.dp
private val FORMA_DO_SHELL = RoundedCornerShape(10.dp)
private val ALTURA_DO_RODAPE = 62.dp
private val ENTRADA_DO_OVERLAY = fadeIn(tween(160, easing = EaseOutStd)) +
    scaleIn(tween(160, easing = EaseOutStd), initialScale = 0.97f, transformOrigin = TransformOrigin(0.5f, 0f))
private val SAIDA_DO_OVERLAY = fadeOut(tween(120, easing = EaseOutStd)) +
    scaleOut(tween(120, easing = EaseOutStd), targetScale = 0.97f, transformOrigin = TransformOrigin(0.5f, 0f))

@Composable
internal fun Modifier.panelSurface(bg: Color, alpha: Float): Modifier =
    if (LocalFundoLiso.current) this.background(bg)
    else this.background(bg.copy(alpha = alpha))

internal fun Modifier.bordaNoAltoContraste(forma: Shape): Modifier =
    if (Obsidian.altoContraste) this.border(1.dp, Obsidian.borderMid, forma) else this

internal fun bordaDoItem(selecao: Color?, comOMouse: Boolean, emRepouso: Color = Obsidian.borderDim): Color = when {
    selecao != null -> selecao
    !Obsidian.altoContraste -> Color.Transparent
    comOMouse -> Obsidian.borderMid
    else -> emRepouso
}

private fun Modifier.larguraDaColunaDasOrbitas(): Modifier = layout { medivel, limites ->
    val sidebar = (LARGURA_SIDEBAR + (limites.maxWidth.toDp() - ONDE_A_SIDEBAR_COMECA_A_CRESCER) * CRESCIMENTO_DA_SIDEBAR)
        .coerceIn(LARGURA_SIDEBAR, LARGURA_SIDEBAR_MAXIMA)
    val largura = sidebar.roundToPx().coerceIn(limites.minWidth, limites.maxWidth)
    val medido = medivel.measure(limites.copy(minWidth = largura, maxWidth = largura))
    layout(medido.width, medido.height) { medido.place(0, 0) }
}

