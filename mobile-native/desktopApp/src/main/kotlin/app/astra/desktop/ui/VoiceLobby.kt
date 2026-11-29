package app.astra.desktop.ui

import androidx.compose.animation.animateColorAsState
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
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.astra.desktop.ui.theme.DmSerif
import app.astra.desktop.ui.theme.Obsidian
import app.astra.desktop.ui.theme.Text
import app.astra.mobile.core.network.dto.ChannelDto
import app.astra.mobile.core.network.dto.ServerMemberDto
import com.composables.icons.lucide.Lucide
import com.composables.icons.lucide.Phone
import com.composables.icons.lucide.Volume2
import app.astra.desktop.ui.theme.Tipo

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun VoiceLobby(
    channel: ChannelDto,
    members: List<ServerMemberDto>,
    presentUserIds: List<String>,
    onJoin: () -> Unit,
) {
    val present = remember(presentUserIds, members) {
        presentUserIds.map { uid -> uid to members.find { it.userId == uid } }
    }

    Column(
        Modifier.fillMaxSize().padding(16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LIcon(Lucide.Volume2, tint = Obsidian.accent, size = 20.dp)
            Spacer(Modifier.width(6.dp))
            Text(
                channel.name,
                style = TextStyle(color = Obsidian.accent, fontSize = 18.sp, fontFamily = DmSerif),
            )
        }
        Spacer(Modifier.height(4.dp))
        Text(
            when (present.size) {
                0 -> "ninguém por aqui ainda"
                1 -> "1 pessoa na sala"
                else -> "${present.size} pessoas na sala"
            },
            style = Tipo.apoio,
        )

        if (present.isNotEmpty()) {
            Spacer(Modifier.height(26.dp))
            FlowRow(
                Modifier.widthIn(max = 520.dp).fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterHorizontally),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                present.forEach { (uid, member) ->
                    val name = member?.user?.displayName ?: member?.user?.username ?: "alguém"
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Box(
                            Modifier
                                .clip(CircleShape)
                                .border(2.dp, userColor(uid), CircleShape)
                                .padding(2.dp),
                        ) {
                            DesktopAvatar(member?.user?.avatarUrl, name, 48)
                        }
                        Spacer(Modifier.height(6.dp))
                        Text(
                            name,
                            style = TextStyle(color = Obsidian.text2, fontSize = 11.sp),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.width(72.dp),
                        )
                    }
                }
            }
        }

        Spacer(Modifier.height(34.dp))
        JoinCallButton(onJoin)
        Spacer(Modifier.height(12.dp))
        Text(
            "entrar na call",
            style = Tipo.apoio,
        )
    }
}

@Composable
private fun JoinCallButton(onJoin: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val hovered by interaction.collectIsHoveredAsState()
    val s = animateFloatAsState(if (hovered) 1.07f else 1f, tween(140), label = "joinScale")
    val fundo by animateColorAsState(
        if (hovered) Obsidian.accent.copy(alpha = 0.14f) else Color.Transparent,
        tween(140),
    )
    Box(
        Modifier
            .graphicsLayer { scaleX = s.value; scaleY = s.value }
            .clickScale(interaction, formaDoFoco = CircleShape)
            .size(62.dp)
            .clip(CircleShape)
            .background(fundo)
            .border(1.dp, Obsidian.accentDim, CircleShape)
            .hoverable(interaction)
            .clickable(interactionSource = interaction, indication = null, onClick = onJoin),
        contentAlignment = Alignment.Center,
    ) {
        LIcon(Lucide.Phone, tint = Obsidian.accent, size = 25.dp, rotulo = "entrar na chamada")
    }
}
