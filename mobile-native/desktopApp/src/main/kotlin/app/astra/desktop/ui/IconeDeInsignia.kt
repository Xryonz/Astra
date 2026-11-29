package app.astra.desktop.ui

import androidx.compose.ui.graphics.vector.ImageVector
import com.composables.icons.lucide.Award
import com.composables.icons.lucide.BookOpen
import com.composables.icons.lucide.Bot
import com.composables.icons.lucide.Camera
import com.composables.icons.lucide.Code
import com.composables.icons.lucide.Crown
import com.composables.icons.lucide.Flag
import com.composables.icons.lucide.Flame
import com.composables.icons.lucide.Gamepad2
import com.composables.icons.lucide.Gem
import com.composables.icons.lucide.Headphones
import com.composables.icons.lucide.Heart
import com.composables.icons.lucide.Leaf
import com.composables.icons.lucide.Lucide
import com.composables.icons.lucide.Medal
import com.composables.icons.lucide.Moon
import com.composables.icons.lucide.Music
import com.composables.icons.lucide.Orbit
import com.composables.icons.lucide.Palette
import com.composables.icons.lucide.Rocket
import com.composables.icons.lucide.Shield
import com.composables.icons.lucide.Sparkle
import com.composables.icons.lucide.Star
import com.composables.icons.lucide.Sun
import com.composables.icons.lucide.Telescope
import com.composables.icons.lucide.Trophy
import com.composables.icons.lucide.Zap

private val iconesDeInsignia: Map<String, ImageVector> = mapOf(
    "estrela" to Lucide.Star,
    "lua" to Lucide.Moon,
    "sol" to Lucide.Sun,
    "orbita" to Lucide.Orbit,
    "foguete" to Lucide.Rocket,
    "luneta" to Lucide.Telescope,
    "coroa" to Lucide.Crown,
    "trofeu" to Lucide.Trophy,
    "medalha" to Lucide.Medal,
    "premio" to Lucide.Award,
    "joia" to Lucide.Gem,
    "escudo" to Lucide.Shield,
    "chama" to Lucide.Flame,
    "raio" to Lucide.Zap,
    "coracao" to Lucide.Heart,
    "musica" to Lucide.Music,
    "controle" to Lucide.Gamepad2,
    "fone" to Lucide.Headphones,
    "paleta" to Lucide.Palette,
    "livro" to Lucide.BookOpen,
    "codigo" to Lucide.Code,
    "camera" to Lucide.Camera,
    "folha" to Lucide.Leaf,
    "bandeira" to Lucide.Flag,
    "robo" to Lucide.Bot,
    "brilho" to Lucide.Sparkle,
)

internal fun iconeDeInsignia(chave: String?): ImageVector? = chave?.let(iconesDeInsignia::get)
