package app.astra.desktop.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.onPointerEvent
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import androidx.compose.ui.graphics.vector.ImageVector
import app.astra.desktop.ui.theme.EaseOutStd
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.ui.theme.Text
import com.composables.icons.lucide.Check
import com.composables.icons.lucide.Lucide
import com.composables.icons.lucide.X
import app.astra.shared.AstraShared
import java.awt.Desktop
import java.net.URI
import app.astra.desktop.ui.theme.Tipo

val LocalOpenImage = staticCompositionLocalOf<(String) -> Unit> { {} }

fun absoluteUrl(url: String): String =
    if (url.startsWith("/")) AstraShared.BASE_URL.trimEnd('/') + url else url

@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun Lightbox(url: String, onClose: () -> Unit) {
    val abs = remember(url) { absoluteUrl(url) }
    val clipboard = LocalClipboardManager.current
    var scale by remember { mutableStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    val reduce = LocalReduceMotion.current
    val reveal = remember { Animatable(if (reduce) 1f else 0f) }
    LaunchedEffect(Unit) { if (reveal.value < 1f) reveal.animateTo(1f, tween(180, easing = EaseOutStd)) }

    Popup(
        popupPositionProvider = CobrindoAJanela,
        onDismissRequest = onClose,
        properties = PopupProperties(focusable = true),
        onPreviewKeyEvent = { e ->
            if (e.key == Key.Escape && e.type == KeyEventType.KeyDown) {
                onClose(); true
            } else {
                false
            }
        },
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { alpha = reveal.value }
                .background(Color.Black.copy(alpha = 0.84f))
                .cliqueDeFundo(onClose)
                .onPointerEvent(PointerEventType.Scroll) { e ->
                    val delta = e.changes.firstOrNull()?.scrollDelta?.y ?: return@onPointerEvent
                    scale = (scale * if (delta < 0) 1.12f else 0.89f).coerceIn(0.4f, 6f)
                },
            contentAlignment = Alignment.Center,
        ) {
            AstraImage(
                url = abs,
                contentDescription = null,
                contentScale = ContentScale.Inside,
                avisarSeGrandeDemais = true,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(48.dp)
                    .graphicsLayer {
                        val enter = 0.96f + 0.04f * reveal.value
                        scaleX = scale * enter
                        scaleY = scale * enter
                        translationX = offset.x
                        translationY = offset.y
                    }
                    .pointerInput(Unit) {
                        detectTapGestures(onDoubleTap = { scale = 1f; offset = Offset.Zero }, onTap = {})
                    }
                    .pointerInput(Unit) {
                        detectDragGestures { change, drag ->
                            change.consume()
                            offset += drag
                        }
                    },
            )
            Row(
                Modifier.align(Alignment.TopEnd).padding(14.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                var copied by remember { mutableStateOf(false) }
                LightboxAction("abrir no navegador") {
                    runCatching { Desktop.getDesktop().browse(URI(abs)) }
                }
                LightboxAction(if (copied) "copiado" else "copiar link", if (copied) Lucide.Check else null) {
                    clipboard.setText(AnnotatedString(abs))
                    copied = true
                }
                LightboxAction(Lucide.X, "fechar", onClose)
            }
        }
    }
}

@Composable
private fun LightboxAction(label: String, icone: ImageVector? = null, onClick: () -> Unit) {
    val src = remember { MutableInteractionSource() }
    val sobre by src.collectIsHoveredAsState()
    Row(
        Modifier
            .clickScale(src, formaDoFoco = RoundedCornerShape(7.dp))
            .clip(RoundedCornerShape(7.dp))
            .background(if (sobre) Obsidian.hover else Obsidian.raised.copy(alpha = 0.85f))
            .border(1.dp, Obsidian.borderDim, RoundedCornerShape(7.dp))
            .hoverable(src)
            .clickable(interactionSource = src, indication = null, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = Tipo.rotulo)
        if (icone != null) {
            Spacer(Modifier.width(4.dp))
            LIcon(icone, tint = Obsidian.text2, size = 12.dp)
        }
    }
}

@Composable
private fun LightboxAction(icon: ImageVector, rotulo: String, onClick: () -> Unit) {
    val src = remember { MutableInteractionSource() }
    val sobre by src.collectIsHoveredAsState()
    Box(
        Modifier
            .clickScale(src, formaDoFoco = RoundedCornerShape(7.dp))
            .clip(RoundedCornerShape(7.dp))
            .background(if (sobre) Obsidian.hover else Obsidian.raised.copy(alpha = 0.85f))
            .border(1.dp, Obsidian.borderDim, RoundedCornerShape(7.dp))
            .hoverable(src)
            .clickable(interactionSource = src, indication = null, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        LIcon(icon, tint = Obsidian.text2, size = 14.dp, rotulo = rotulo)
    }
}
