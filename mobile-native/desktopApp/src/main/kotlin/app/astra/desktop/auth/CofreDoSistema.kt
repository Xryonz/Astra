package app.astra.desktop.auth

import java.util.concurrent.TimeUnit

internal class CofreDoSistema(private val conta: String) {
    fun guardar(valor: ByteArray): Boolean =
        executar(listOf("store", "--label=Astra", "service", SERVICO, "account", conta), valor)?.codigo == 0

    fun ler(): ByteArray? =
        executar(listOf("lookup", "service", SERVICO, "account", conta))?.takeIf { it.codigo == 0 }?.saida

    fun apagar() {
        executar(listOf("clear", "service", SERVICO, "account", conta))
    }

    private class Resultado(val codigo: Int, val saida: ByteArray)

    private fun executar(argumentos: List<String>, entrada: ByteArray? = null): Resultado? = runCatching {
        val processo = ProcessBuilder(listOf("secret-tool") + argumentos)
            .redirectError(ProcessBuilder.Redirect.DISCARD)
            .start()
        processo.outputStream.use { if (entrada != null) it.write(entrada) }
        if (processo.waitFor(LIMITE_EM_SEGUNDOS, TimeUnit.SECONDS)) {
            Resultado(processo.exitValue(), processo.inputStream.readBytes())
        } else {
            processo.destroyForcibly()
            null
        }
    }.getOrNull()

    private companion object {
        const val SERVICO = "astra"
        const val LIMITE_EM_SEGUNDOS = 10L
    }
}
