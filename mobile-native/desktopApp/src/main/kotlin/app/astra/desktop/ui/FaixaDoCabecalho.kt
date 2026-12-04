package app.astra.desktop.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

class FaixaDoCabecalho {
    var conteudo by mutableStateOf<(@Composable () -> Unit)?>(null)
}
