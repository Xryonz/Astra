package app.astra.desktop.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import app.astra.desktop.shell.PessoaNaColuna
import app.astra.desktop.ui.theme.EaseOutStd
import app.astra.desktop.ui.theme.EaseSpatial
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.ui.theme.PAINEL_DA_BORDA_MS

private val LARGURA_DA_COLUNA = 280.dp
private val FORMA_DA_COLUNA = RoundedCornerShape(topStart = 10.dp, bottomStart = 10.dp, topEnd = 0.dp, bottomEnd = 0.dp)
private const val SAIDA_DA_COLUNA_MS = 160
private const val EMPURRAO_MS = 220
private const val TROCA_DE_PESSOA_MS = 160

private class UltimoDaColuna(var pessoa: PessoaNaColuna?, var comLista: Boolean)

private data class ConteudoDaColuna(val pessoa: PessoaNaColuna?, val comLista: Boolean)

@Composable
internal fun ColunaDaDireita(
    visivel: Boolean,
    comLista: Boolean,
    pessoa: PessoaNaColuna?,
    saiuDaConstelacao: Boolean,
    lista: @Composable () -> Unit,
    cartao: @Composable (PessoaNaColuna, Boolean) -> Unit,
) {
    val reduzir = LocalReduceMotion.current
    val ultimo = remember { UltimoDaColuna(pessoa, comLista) }
    SideEffect {
        if (visivel) {
            ultimo.pessoa = pessoa
            ultimo.comLista = comLista
        }
    }
    val pessoaMostrada = if (visivel) pessoa else ultimo.pessoa
    val listaMostrada = if (visivel) comLista else ultimo.comLista
    AnimatedVisibility(
        visible = visivel,
        enter = if (reduzir) EnterTransition.None else
            slideInHorizontally(tween(PAINEL_DA_BORDA_MS, easing = EaseSpatial)) { it },
        exit = if (reduzir || (saiuDaConstelacao && listaMostrada)) ExitTransition.None else
            slideOutHorizontally(tween(SAIDA_DA_COLUNA_MS, easing = EaseOutStd)) { it },
    ) {
        Box(
            Modifier
                .width(LARGURA_DA_COLUNA)
                .fillMaxHeight()
                .clip(FORMA_DA_COLUNA)
                .panelSurface(Obsidian.base, 0.62f)
                .bordaNoAltoContraste(FORMA_DA_COLUNA),
        ) {
            AnimatedContent(
                targetState = ConteudoDaColuna(pessoaMostrada, listaMostrada),
                transitionSpec = { transicaoDaColuna(reduzir) },
                label = "colunaDaDireita",
            ) { alvo ->
                val quem = alvo.pessoa
                if (quem == null) lista() else cartao(quem, alvo.comLista)
            }
        }
    }
}

private fun AnimatedContentTransitionScope<ConteudoDaColuna>.transicaoDaColuna(reduzir: Boolean): ContentTransform {
    if (reduzir) return EnterTransition.None togetherWith ExitTransition.None
    if (initialState.pessoa != null && targetState.pessoa != null) {
        return fadeIn(tween(TROCA_DE_PESSOA_MS, easing = EaseOutStd)) togetherWith
            fadeOut(tween(TROCA_DE_PESSOA_MS, easing = EaseOutStd))
    }
    val sentido = if (targetState.pessoa != null) 1 else -1
    return slideInHorizontally(tween(EMPURRAO_MS, easing = EaseOutStd)) { sentido * it } togetherWith
        slideOutHorizontally(tween(EMPURRAO_MS, easing = EaseOutStd)) { -sentido * it }
}
