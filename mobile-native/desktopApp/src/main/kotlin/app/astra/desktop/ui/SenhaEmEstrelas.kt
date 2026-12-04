package app.astra.desktop.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.TextLayoutResult
import app.astra.desktop.ui.theme.EaseOutStd
import app.astra.desktop.ui.theme.Obsidian
import kotlinx.coroutines.launch

private const val NASCIMENTO_DA_ESTRELA_MS = 160
private const val RAIO_NA_CAIXA = 0.5f

internal fun DrawScope.estrelaDeQuatroPontas(centro: Offset, raio: Float, cor: Color, caminho: Path) {
    caminho.reset()
    caminho.moveTo(centro.x, centro.y - raio)
    caminho.quadraticTo(centro.x, centro.y, centro.x + raio, centro.y)
    caminho.quadraticTo(centro.x, centro.y, centro.x, centro.y + raio)
    caminho.quadraticTo(centro.x, centro.y, centro.x - raio, centro.y)
    caminho.quadraticTo(centro.x, centro.y, centro.x, centro.y - raio)
    caminho.close()
    drawPath(caminho, cor)
}

internal fun TextLayoutResult?.seCabeEmEstrelas(
    senha: Boolean,
    revelada: Boolean,
    larguraDaCaixa: Int,
): TextLayoutResult? = takeIf { senha && !revelada && this != null && size.width <= larguraDaCaixa }

internal fun Modifier.medirLargura(ativo: Boolean, aoMedir: (Int) -> Unit): Modifier =
    if (ativo) onSizeChanged { aoMedir(it.width) } else this

internal fun aoDispor(ativo: Boolean, aoDispor: (TextLayoutResult) -> Unit): (TextLayoutResult) -> Unit =
    if (ativo) aoDispor else { _ -> }

@Composable
internal fun EstrelasDaSenha(quantidade: Int, disposicao: TextLayoutResult, modifier: Modifier = Modifier) {
    val reduzMovimento = LocalReduceMotion.current
    val escalas = remember { mutableStateListOf<Animatable<Float, AnimationVector1D>>() }
    val caminho = remember { Path() }
    LaunchedEffect(quantidade) {
        while (escalas.size > quantidade) escalas.removeAt(escalas.lastIndex)
        repeat(quantidade - escalas.size) { escalas.add(Animatable(if (reduzMovimento) 1f else 0f)) }
        if (!reduzMovimento) {
            escalas.forEach {
                if (it.value < 1f) launch { it.animateTo(1f, tween(NASCIMENTO_DA_ESTRELA_MS, easing = EaseOutStd)) }
            }
        }
    }
    Canvas(modifier) {
        val letras = minOf(escalas.size, disposicao.layoutInput.text.length, quantidade)
        for (i in 0 until letras) {
            val caixa = disposicao.getBoundingBox(i)
            val raio = minOf(caixa.width, caixa.height) * RAIO_NA_CAIXA * escalas[i].value
            estrelaDeQuatroPontas(caixa.center, raio, Obsidian.text1, caminho)
        }
    }
}
