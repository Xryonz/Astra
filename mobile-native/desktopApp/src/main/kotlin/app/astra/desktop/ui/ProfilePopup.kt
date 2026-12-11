package app.astra.desktop.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.dp
import app.astra.desktop.shell.PessoaNaColuna
import app.astra.desktop.ui.theme.Obsidian
import app.astra.mobile.core.network.UserApi
import app.astra.mobile.core.network.dto.AtividadeDto
import app.astra.mobile.core.network.dto.MemberRoleDto
import app.astra.mobile.core.network.dto.ProfileUserDto
import app.astra.mobile.core.network.dto.ProfileViewWrapper
import com.composables.icons.lucide.Lucide
import com.composables.icons.lucide.X
import org.koin.core.context.GlobalContext

private const val CACHE_MS = 5 * 60_000L

private val profileCache = mutableMapOf<String, Pair<ProfileViewWrapper, Long>>()

private fun cached(userId: String): ProfileViewWrapper? =
    profileCache[userId]?.takeIf { System.currentTimeMillis() - it.second < CACHE_MS }?.first

private fun lembrarPerfil(userId: String, visao: ProfileViewWrapper) {
    val agora = System.currentTimeMillis()
    profileCache.entries.removeAll { agora - it.value.second >= CACHE_MS }
    profileCache[userId] = visao to agora
}

fun invalidateProfileCache(userId: String) {
    profileCache.remove(userId)
}

@Composable
fun ProfileAnchor(
    userId: String,
    cargos: List<MemberRoleDto> = emptyList(),
    forma: Shape = RoundedCornerShape(8.dp),
    content: @Composable () -> Unit,
) {
    val toque = remember { MutableInteractionSource() }
    val acoes = LocalAcoesDoPerfil.current
    Box(
        Modifier
            .veuDoAperto(toque, forma)
            .clickable(interactionSource = toque, indication = null) { acoes.abrirNaColuna(userId, cargos) },
    ) {
        content()
    }
}

@Composable
internal fun PerfilNaColuna(
    pessoa: PessoaNaColuna,
    isMe: Boolean,
    comLista: Boolean,
    aoFechar: () -> Unit,
    onStartDm: (String, String) -> Unit,
) {
    val koin = GlobalContext.get()
    val userId = pessoa.userId
    var visao by remember(userId) { mutableStateOf(cached(userId)) }
    var falhou by remember(userId) { mutableStateOf(false) }
    LaunchedEffect(userId, falhou) {
        if (visao == null && !falhou) {
            visao = runCatching { koin.get<UserApi>().profile(userId).data }.getOrNull()
                ?.also { lembrarPerfil(userId, it) }
            falhou = visao == null
        }
    }
    var atividade by remember(userId) { mutableStateOf<AtividadeDto?>(null) }
    LaunchedEffect(userId) {
        atividade = runCatching { koin.get<UserApi>().activity(userId).data?.get(userId) }.getOrNull()
    }
    var full by remember(userId) { mutableStateOf(false) }

    Box(Modifier.fillMaxSize()) {
        val v = visao
        if (v == null) {
            PerfilQueNaoChegou(falhou, aoTentarDeNovo = { falhou = false })
        } else {
            ProfileCard(
                dados = v.user.paraCartao().copy(
                    atividade = atividade?.text,
                    atividadeDesde = atividade?.since ?: 0L,
                    corDoNome = LocalCoresDeCargo.current[userId],
                ),
                variante = CardVariante.COLUNA,
                modifier = Modifier.fillMaxSize(),
                servidoresEmComum = v.mutualServers,
                amigosEmComum = v.mutualFriends,
                cargos = pessoa.cargos,
            ) {
                BotoesDoCartao(v.user, isMe, aoFechar, onStartDm, onOpenFull = { full = true })
            }
        }
        ControleSobreOBanner(
            comLista = comLista,
            aoFechar = aoFechar,
            modifier = Modifier.align(if (comLista) Alignment.TopStart else Alignment.TopEnd).padding(8.dp),
        )
    }
    if (full) {
        ProfilePage(
            userId = userId,
            isMe = isMe,
            onStartDm = { u, t -> full = false; onStartDm(u, t) },
            onClose = { full = false },
        )
    }
}

@Composable
private fun PerfilQueNaoChegou(falhou: Boolean, aoTentarDeNovo: () -> Unit) {
    Box(Modifier.fillMaxSize().profileCardBackdrop(null)) {
        if (falhou) {
            PalcoQueFalhou("não foi possível carregar o perfil.", podeTentar = true, onRetry = aoTentarDeNovo)
        } else {
            EsperaNoTopo(true)
        }
    }
}

@Composable
private fun ControleSobreOBanner(comLista: Boolean, aoFechar: () -> Unit, modifier: Modifier) {
    Box(modifier.background(Obsidian.void.copy(alpha = 0.55f), RoundedCornerShape(8.dp))) {
        if (comLista) BotaoDeVoltar(aoFechar, sobreImagem = true)
        else BotaoIcone(Lucide.X, "fechar", onClick = aoFechar)
    }
}

@Composable
private fun BotoesDoCartao(
    p: ProfileUserDto,
    isMe: Boolean,
    aoFechar: () -> Unit,
    onStartDm: (String, String) -> Unit,
    onOpenFull: () -> Unit,
) {
    val acoes = LocalAcoesDoPerfil.current
    val nome = p.displayName ?: p.username
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (isMe) {
            BotaoDeDialogo(
                "editar perfil",
                TipoDeBotao.PRINCIPAL,
                onClick = { aoFechar(); acoes.editarPerfil() },
                modifier = Modifier.weight(1f),
            )
        } else {
            BotaoDeDialogo(
                "sussurrar",
                TipoDeBotao.PRINCIPAL,
                onClick = { aoFechar(); onStartDm(p.username, nome) },
                modifier = Modifier.weight(1f),
            )
            if (p.username != USUARIO_DA_BOT) {
                BotaoDeDialogo(
                    "chamar",
                    TipoDeBotao.SECUNDARIO,
                    onClick = { aoFechar(); acoes.chamar(p.username, nome) },
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
    Spacer(Modifier.height(8.dp))
    BotaoDeDialogo(
        "ver perfil completo",
        TipoDeBotao.SECUNDARIO,
        onClick = onOpenFull,
        modifier = Modifier.fillMaxWidth(),
    )
}
