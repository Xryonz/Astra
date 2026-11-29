package app.astra.desktop.auth

import app.astra.shared.AstraShared
import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.awt.Desktop
import java.net.InetSocketAddress
import java.net.URI
import java.net.URLDecoder
import java.nio.charset.StandardCharsets
import java.security.SecureRandom

object GoogleAuthFlow {

    private const val TIMEOUT_MS = 120_000L
    private const val EMAIL_SEM_CONFIRMACAO =
        "Já existe uma conta com este e-mail, ainda sem confirmação. Entre com a senha e confirme o e-mail; " +
            "depois o login com Google passa a funcionar."

    suspend fun captureRefreshToken(): Result<String> = withContext(Dispatchers.IO) {
        val nonce = randomNonce()
        val deferred = CompletableDeferred<Result<String>>()

        val server = runCatching { HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0) }
            .getOrElse { return@withContext Result.failure(Exception("Não foi possível abrir a porta local")) }
        val port = server.address.port

        server.createContext("/callback") { ex ->
            val params = parseQuery(ex.requestURI.rawQuery)
            val status = when {
                params["nonce"] != nonce -> {
                    complete(deferred, Result.failure(Exception("Falha de segurança (nonce)")))
                    "nonce"
                }
                params["refresh"] != null -> {
                    complete(deferred, Result.success(params["refresh"]!!))
                    "ok"
                }
                params["error"] == "google_email_unregistered" -> {
                    complete(deferred, Result.failure(Exception("Ainda não existe cadastro no Astra com esta conta Google. Crie uma conta primeiro.")))
                    "unreg"
                }
                params["error"] == "google_email_unconfirmed" -> {
                    complete(deferred, Result.failure(Exception(EMAIL_SEM_CONFIRMACAO)))
                    "unconf"
                }
                else -> {
                    complete(deferred, Result.failure(Exception("Não foi possível entrar com o Google")))
                    "err"
                }
            }
            redirect(ex, "/done?s=$status")
        }
        server.createContext("/done") { ex ->
            val s = parseQuery(ex.requestURI.rawQuery)["s"]
            serveHtml(ex, page(fraseDoFim(s), ok = s == "ok"))
        }
        server.start()

        val opened = runCatching {
            val url = "${AstraShared.BASE_URL}api/auth/google?platform=desktop&port=$port&nonce=$nonce"
            if (Desktop.isDesktopSupported() && Desktop.getDesktop().isSupported(Desktop.Action.BROWSE)) {
                Desktop.getDesktop().browse(URI(url)); true
            } else false
        }.getOrDefault(false)

        if (!opened) {
            runCatching { server.stop(0) }
            return@withContext Result.failure(Exception("Não foi possível abrir o navegador"))
        }

        val out = withTimeoutOrNull(TIMEOUT_MS) { deferred.await() }
            ?: Result.failure(Exception("Tempo esgotado. Tente de novo."))
        Thread {
            try { Thread.sleep(3000); server.stop(2) } catch (_: Exception) { runCatching { server.stop(0) } }
        }.apply { isDaemon = true }.start()
        out
    }

    private fun fraseDoFim(status: String?): String = when (status) {
        "ok" -> "Conectado ao Astra. Pode fechar esta aba e voltar ao app."
        "unreg" -> "Ainda não existe cadastro no Astra com esta conta Google. Crie uma conta primeiro."
        "unconf" -> EMAIL_SEM_CONFIRMACAO
        "nonce" -> "Não foi possível confirmar o login. Tente de novo."
        else -> "Não foi possível entrar com o Google."
    }

    private fun complete(d: CompletableDeferred<Result<String>>, r: Result<String>) {
        if (!d.isCompleted) d.complete(r)
    }

    private fun randomNonce(): String {
        val alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        val rnd = SecureRandom()
        return buildString { repeat(24) { append(alphabet[rnd.nextInt(alphabet.length)]) } }
    }

    private fun parseQuery(raw: String?): Map<String, String> {
        if (raw.isNullOrBlank()) return emptyMap()
        return raw.split('&').mapNotNull { part ->
            val i = part.indexOf('=')
            if (i <= 0) return@mapNotNull null
            val k = runCatching { URLDecoder.decode(part.substring(0, i), StandardCharsets.UTF_8) }.getOrNull() ?: return@mapNotNull null
            val v = runCatching { URLDecoder.decode(part.substring(i + 1), StandardCharsets.UTF_8) }.getOrNull() ?: return@mapNotNull null
            k to v
        }.toMap()
    }

    private fun redirect(ex: HttpExchange, location: String) {
        ex.responseHeaders.add("Location", location)
        runCatching {
            ex.sendResponseHeaders(302, -1)
            ex.responseBody.close()
        }
    }

    private fun serveHtml(ex: HttpExchange, html: String) {
        val bytes = html.toByteArray(StandardCharsets.UTF_8)
        ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
        runCatching {
            ex.sendResponseHeaders(200, bytes.size.toLong())
            ex.responseBody.use { it.write(bytes) }
        }
    }

    private fun page(msg: String, ok: Boolean): String {
        val msgColor = if (ok) "#c0c0c6" else "#8c8c94"
        return """
            <!doctype html><html lang="pt-br"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <title>Astra</title>
            <style>
            :root{color-scheme:dark}
            *{margin:0;box-sizing:border-box}
            body{background:#06060e;color:#e4e4eb;
            font-family:system-ui,-apple-system,"Segoe UI",sans-serif;
            display:flex;align-items:center;justify-content:center;min-height:100vh}
            .card{text-align:center;padding:44px 52px}
            .glyph{color:#d4d8e0;line-height:1;margin-bottom:22px}
            .glyph svg{display:block;margin:0 auto;width:46px;height:46px}
            h1{font-weight:300;letter-spacing:5px;font-size:22px;margin-bottom:14px}
            p{font-size:14px;line-height:1.5;max-width:300px;color:$msgColor}
            </style></head>
            <body><div class="card">
            <div class="glyph"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9.937 15.5A2 2 0 0 0 8.5 14.063l-6.135-1.582a.5.5 0 0 1 0-.962L8.5 9.936A2 2 0 0 0 9.937 8.5l1.582-6.135a.5.5 0 0 1 .963 0L14.063 8.5A2 2 0 0 0 15.5 9.937l6.135 1.581a.5.5 0 0 1 0 .964L15.5 14.063a2 2 0 0 0-1.437 1.437l-1.582 6.135a.5.5 0 0 1-.963 0z"/></svg></div>
            <h1>ASTRA</h1>
            <p>$msg</p>
            </div></body></html>
        """.trimIndent()
    }
}
