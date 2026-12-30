import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'textos_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of Textos
/// returned by `Textos.of(context)`.
///
/// Applications need to include `Textos.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/textos.dart';
///
/// return MaterialApp(
///   localizationsDelegates: Textos.localizationsDelegates,
///   supportedLocales: Textos.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the Textos.supportedLocales
/// property.
abstract class Textos {
  Textos(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static Textos of(BuildContext context) {
    return Localizations.of<Textos>(context, Textos)!;
  }

  static const LocalizationsDelegate<Textos> delegate = _TextosDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('pt')];

  /// No description provided for @aplicativoTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Astra'**
  String get aplicativoTitulo;

  /// No description provided for @aplicativoConectando.
  ///
  /// In pt, this message translates to:
  /// **'Conectando…'**
  String get aplicativoConectando;

  /// No description provided for @entradaEmail.
  ///
  /// In pt, this message translates to:
  /// **'E-mail'**
  String get entradaEmail;

  /// No description provided for @entradaSenha.
  ///
  /// In pt, this message translates to:
  /// **'Senha'**
  String get entradaSenha;

  /// No description provided for @entradaEntrar.
  ///
  /// In pt, this message translates to:
  /// **'Entrar'**
  String get entradaEntrar;

  /// No description provided for @entradaEntrando.
  ///
  /// In pt, this message translates to:
  /// **'Entrando…'**
  String get entradaEntrando;

  /// No description provided for @entradaErroDadosInvalidos.
  ///
  /// In pt, this message translates to:
  /// **'O e-mail informado não é válido. Confira e tente de novo.'**
  String get entradaErroDadosInvalidos;

  /// No description provided for @entradaErroCredenciais.
  ///
  /// In pt, this message translates to:
  /// **'E-mail ou senha incorretos. Confira os dados e tente de novo.'**
  String get entradaErroCredenciais;

  /// No description provided for @entradaErroMuitasTentativas.
  ///
  /// In pt, this message translates to:
  /// **'Muitas tentativas seguidas. Aguarde 15 minutos e tente de novo.'**
  String get entradaErroMuitasTentativas;

  /// No description provided for @entradaErroSemConexao.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível alcançar o servidor. Confira a conexão e tente de novo.'**
  String get entradaErroSemConexao;

  /// No description provided for @entradaErroServidor.
  ///
  /// In pt, this message translates to:
  /// **'O servidor não respondeu como esperado. Tente de novo em instantes.'**
  String get entradaErroServidor;

  /// No description provided for @falhaTentarDeNovo.
  ///
  /// In pt, this message translates to:
  /// **'Tentar de novo'**
  String get falhaTentarDeNovo;

  /// No description provided for @telaInicialDicaMembros.
  ///
  /// In pt, this message translates to:
  /// **'Toque de novo para ver os membros'**
  String get telaInicialDicaMembros;

  /// No description provided for @telaInicialDicaCanais.
  ///
  /// In pt, this message translates to:
  /// **'Toque de novo para ver os canais'**
  String get telaInicialDicaCanais;

  /// No description provided for @telaInicialCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando constelações…'**
  String get telaInicialCarregando;

  /// No description provided for @telaInicialVazia.
  ///
  /// In pt, this message translates to:
  /// **'Você ainda não participa de nenhuma constelação.'**
  String get telaInicialVazia;

  /// No description provided for @barraMembros.
  ///
  /// In pt, this message translates to:
  /// **'{membros, plural, =1{1 membro} other{{membros} membros}} · {online} online'**
  String barraMembros(int membros, int online);

  /// No description provided for @barraConectadoComo.
  ///
  /// In pt, this message translates to:
  /// **'Conectado como {nome}'**
  String barraConectadoComo(String nome);

  /// No description provided for @barraConectado.
  ///
  /// In pt, this message translates to:
  /// **'Conectado'**
  String get barraConectado;

  /// No description provided for @barraSair.
  ///
  /// In pt, this message translates to:
  /// **'Sair'**
  String get barraSair;

  /// No description provided for @canaisTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Canais'**
  String get canaisTitulo;

  /// No description provided for @canaisVazio.
  ///
  /// In pt, this message translates to:
  /// **'Esta constelação ainda não tem canais.'**
  String get canaisVazio;

  /// No description provided for @canaisRotuloDeVoz.
  ///
  /// In pt, this message translates to:
  /// **'Canal de voz {nome}'**
  String canaisRotuloDeVoz(String nome);

  /// No description provided for @canaisRotuloDeTexto.
  ///
  /// In pt, this message translates to:
  /// **'Canal de texto {nome}'**
  String canaisRotuloDeTexto(String nome);

  /// No description provided for @canaisItemDeVoz.
  ///
  /// In pt, this message translates to:
  /// **'voz · {nome}'**
  String canaisItemDeVoz(String nome);

  /// No description provided for @canaisRotuloDeVozComPessoas.
  ///
  /// In pt, this message translates to:
  /// **'Canal de voz {nome}, com {pessoas}'**
  String canaisRotuloDeVozComPessoas(String nome, String pessoas);

  /// No description provided for @canaisPessoaDesconhecida.
  ///
  /// In pt, this message translates to:
  /// **'Pessoa desconhecida'**
  String get canaisPessoaDesconhecida;

  /// No description provided for @canaisPessoaComEstado.
  ///
  /// In pt, this message translates to:
  /// **'{nome} ({estados})'**
  String canaisPessoaComEstado(String nome, String estados);

  /// No description provided for @canaisEstadoFalando.
  ///
  /// In pt, this message translates to:
  /// **'falando'**
  String get canaisEstadoFalando;

  /// No description provided for @canaisEstadoMudo.
  ///
  /// In pt, this message translates to:
  /// **'mudo'**
  String get canaisEstadoMudo;

  /// No description provided for @canaisEstadoSemOuvir.
  ///
  /// In pt, this message translates to:
  /// **'sem ouvir'**
  String get canaisEstadoSemOuvir;

  /// No description provided for @vozSalaDesconhecida.
  ///
  /// In pt, this message translates to:
  /// **'Sala de voz'**
  String get vozSalaDesconhecida;

  /// No description provided for @vozEntrando.
  ///
  /// In pt, this message translates to:
  /// **'Entrando…'**
  String get vozEntrando;

  /// No description provided for @vozConectado.
  ///
  /// In pt, this message translates to:
  /// **'Conectado'**
  String get vozConectado;

  /// No description provided for @vozReconectando.
  ///
  /// In pt, this message translates to:
  /// **'Reconectando…'**
  String get vozReconectando;

  /// No description provided for @vozFalhaSemMotor.
  ///
  /// In pt, this message translates to:
  /// **'O motor de voz não foi encontrado neste computador.'**
  String get vozFalhaSemMotor;

  /// No description provided for @vozFalhaSemCredencial.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível obter a permissão para entrar. Toque no canal para tentar de novo.'**
  String get vozFalhaSemCredencial;

  /// No description provided for @vozFalhaNaoEntrou.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível entrar na sala. Toque no canal para tentar de novo.'**
  String get vozFalhaNaoEntrou;

  /// No description provided for @vozFalhaSemResposta.
  ///
  /// In pt, this message translates to:
  /// **'A sala não respondeu. Toque no canal para tentar de novo.'**
  String get vozFalhaSemResposta;

  /// No description provided for @vozFalhaEncerrada.
  ///
  /// In pt, this message translates to:
  /// **'A chamada foi encerrada. Toque no canal para entrar de novo.'**
  String get vozFalhaEncerrada;

  /// No description provided for @vozFalhaNaoVoltou.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível reconectar à sala. Toque no canal para tentar de novo.'**
  String get vozFalhaNaoVoltou;

  /// No description provided for @vozSilenciarMicrofone.
  ///
  /// In pt, this message translates to:
  /// **'Silenciar microfone'**
  String get vozSilenciarMicrofone;

  /// No description provided for @vozReativarMicrofone.
  ///
  /// In pt, this message translates to:
  /// **'Reativar microfone'**
  String get vozReativarMicrofone;

  /// No description provided for @vozEnsurdecer.
  ///
  /// In pt, this message translates to:
  /// **'Ensurdecer'**
  String get vozEnsurdecer;

  /// No description provided for @vozVoltarAOuvir.
  ///
  /// In pt, this message translates to:
  /// **'Voltar a ouvir'**
  String get vozVoltarAOuvir;

  /// No description provided for @vozSairDaChamada.
  ///
  /// In pt, this message translates to:
  /// **'Sair da chamada'**
  String get vozSairDaChamada;

  /// No description provided for @membrosTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Membros'**
  String get membrosTitulo;

  /// No description provided for @membrosCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando membros…'**
  String get membrosCarregando;

  /// No description provided for @membrosRotuloOnline.
  ///
  /// In pt, this message translates to:
  /// **'{nome}, online'**
  String membrosRotuloOnline(String nome);

  /// No description provided for @membrosRotuloOffline.
  ///
  /// In pt, this message translates to:
  /// **'{nome}, offline'**
  String membrosRotuloOffline(String nome);

  /// No description provided for @sussurrosTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Sussurros'**
  String get sussurrosTitulo;

  /// No description provided for @sussurrosCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando sussurros…'**
  String get sussurrosCarregando;

  /// No description provided for @sussurrosVazio.
  ///
  /// In pt, this message translates to:
  /// **'Você ainda não tem sussurros.'**
  String get sussurrosVazio;

  /// No description provided for @sussurrosRecusado.
  ///
  /// In pt, this message translates to:
  /// **'Não é possível conversar com essa pessoa.'**
  String get sussurrosRecusado;

  /// No description provided for @sussurrosRotulo.
  ///
  /// In pt, this message translates to:
  /// **'Sussurro com {nome}'**
  String sussurrosRotulo(String nome);

  /// No description provided for @colunaVoltarPara.
  ///
  /// In pt, this message translates to:
  /// **'Voltar para {destino}'**
  String colunaVoltarPara(String destino);

  /// No description provided for @presencaOnline.
  ///
  /// In pt, this message translates to:
  /// **'online'**
  String get presencaOnline;

  /// No description provided for @presencaAusente.
  ///
  /// In pt, this message translates to:
  /// **'ausente'**
  String get presencaAusente;

  /// No description provided for @presencaNaoPerturbe.
  ///
  /// In pt, this message translates to:
  /// **'não perturbe'**
  String get presencaNaoPerturbe;

  /// No description provided for @presencaOffline.
  ///
  /// In pt, this message translates to:
  /// **'offline'**
  String get presencaOffline;

  /// No description provided for @perfilCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando perfil…'**
  String get perfilCarregando;

  /// No description provided for @perfilCargos.
  ///
  /// In pt, this message translates to:
  /// **'Cargos'**
  String get perfilCargos;

  /// No description provided for @perfilSussurrar.
  ///
  /// In pt, this message translates to:
  /// **'Sussurrar'**
  String get perfilSussurrar;

  /// No description provided for @perfilAmigosEmComum.
  ///
  /// In pt, this message translates to:
  /// **'{quantidade, plural, =1{1 amigo em comum} other{{quantidade} amigos em comum}}'**
  String perfilAmigosEmComum(int quantidade);

  /// No description provided for @perfilConstelacoesEmComum.
  ///
  /// In pt, this message translates to:
  /// **'{quantidade, plural, =1{1 constelação em comum} other{{quantidade} constelações em comum}}'**
  String perfilConstelacoesEmComum(int quantidade);

  /// No description provided for @perfilDesde.
  ///
  /// In pt, this message translates to:
  /// **'nas estrelas desde {data}'**
  String perfilDesde(DateTime data);

  /// No description provided for @conversaResponder.
  ///
  /// In pt, this message translates to:
  /// **'Responder'**
  String get conversaResponder;

  /// No description provided for @conversaEditar.
  ///
  /// In pt, this message translates to:
  /// **'Editar'**
  String get conversaEditar;

  /// No description provided for @conversaApagar.
  ///
  /// In pt, this message translates to:
  /// **'Apagar'**
  String get conversaApagar;

  /// No description provided for @conversaApagarTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Apagar mensagem'**
  String get conversaApagarTitulo;

  /// No description provided for @conversaApagarTexto.
  ///
  /// In pt, this message translates to:
  /// **'Ela some para todos e não pode ser desfeita.'**
  String get conversaApagarTexto;

  /// No description provided for @conversaCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando mensagens…'**
  String get conversaCarregando;

  /// No description provided for @conversaCarregandoAnteriores.
  ///
  /// In pt, this message translates to:
  /// **'Carregando mensagens anteriores…'**
  String get conversaCarregandoAnteriores;

  /// No description provided for @conversaVazia.
  ///
  /// In pt, this message translates to:
  /// **'Esta conversa ainda não tem mensagens.'**
  String get conversaVazia;

  /// No description provided for @conversaDica.
  ///
  /// In pt, this message translates to:
  /// **'Escreva em #{nome}…'**
  String conversaDica(String nome);

  /// No description provided for @conversaDicaSussurro.
  ///
  /// In pt, this message translates to:
  /// **'Escreva para {nome}…'**
  String conversaDicaSussurro(String nome);

  /// No description provided for @conversaEnviar.
  ///
  /// In pt, this message translates to:
  /// **'Enviar'**
  String get conversaEnviar;

  /// No description provided for @conversaSalvar.
  ///
  /// In pt, this message translates to:
  /// **'Salvar'**
  String get conversaSalvar;

  /// No description provided for @conversaEditando.
  ///
  /// In pt, this message translates to:
  /// **'Editando mensagem'**
  String get conversaEditando;

  /// No description provided for @conversaRespondendoA.
  ///
  /// In pt, this message translates to:
  /// **'Respondendo a {autor}'**
  String conversaRespondendoA(String autor);

  /// No description provided for @conversaEmRespostaA.
  ///
  /// In pt, this message translates to:
  /// **'Em resposta a {autor}: {resumo}'**
  String conversaEmRespostaA(String autor, String resumo);

  /// No description provided for @conversaOriginalApagado.
  ///
  /// In pt, this message translates to:
  /// **'Mensagem apagada'**
  String get conversaOriginalApagado;

  /// No description provided for @conversaOriginalImagem.
  ///
  /// In pt, this message translates to:
  /// **'Imagem'**
  String get conversaOriginalImagem;

  /// No description provided for @conversaOriginalGif.
  ///
  /// In pt, this message translates to:
  /// **'GIF'**
  String get conversaOriginalGif;

  /// No description provided for @conversaOriginalArquivo.
  ///
  /// In pt, this message translates to:
  /// **'Arquivo'**
  String get conversaOriginalArquivo;

  /// No description provided for @conversaIrParaOriginal.
  ///
  /// In pt, this message translates to:
  /// **'Ir para a mensagem original'**
  String get conversaIrParaOriginal;

  /// No description provided for @conversaCancelar.
  ///
  /// In pt, this message translates to:
  /// **'Cancelar'**
  String get conversaCancelar;

  /// No description provided for @conversaEditada.
  ///
  /// In pt, this message translates to:
  /// **'editada'**
  String get conversaEditada;

  /// No description provided for @anexoSemNome.
  ///
  /// In pt, this message translates to:
  /// **'Anexo'**
  String get anexoSemNome;

  /// No description provided for @anexoImagem.
  ///
  /// In pt, this message translates to:
  /// **'Imagem {nome}'**
  String anexoImagem(String nome);

  /// No description provided for @anexoGif.
  ///
  /// In pt, this message translates to:
  /// **'GIF {nome}'**
  String anexoGif(String nome);

  /// No description provided for @anexoGifSelo.
  ///
  /// In pt, this message translates to:
  /// **'GIF'**
  String get anexoGifSelo;

  /// No description provided for @anexoReproduzir.
  ///
  /// In pt, this message translates to:
  /// **'Reproduzir {nome}'**
  String anexoReproduzir(String nome);

  /// No description provided for @anexoParar.
  ///
  /// In pt, this message translates to:
  /// **'Parar {nome}'**
  String anexoParar(String nome);

  /// No description provided for @anexoImagemIndisponivel.
  ///
  /// In pt, this message translates to:
  /// **'Imagem indisponível'**
  String get anexoImagemIndisponivel;

  /// No description provided for @anexoArquivo.
  ///
  /// In pt, this message translates to:
  /// **'Arquivo {nome}'**
  String anexoArquivo(String nome);

  /// No description provided for @anexoArquivoComTamanho.
  ///
  /// In pt, this message translates to:
  /// **'Arquivo {nome}, {tamanho}'**
  String anexoArquivoComTamanho(String nome, String tamanho);

  /// No description provided for @anexoBytes.
  ///
  /// In pt, this message translates to:
  /// **'{valor} B'**
  String anexoBytes(int valor);

  /// No description provided for @anexoKilobytes.
  ///
  /// In pt, this message translates to:
  /// **'{valor} KB'**
  String anexoKilobytes(double valor);

  /// No description provided for @anexoMegabytes.
  ///
  /// In pt, this message translates to:
  /// **'{valor} MB'**
  String anexoMegabytes(double valor);

  /// No description provided for @conversaRestam.
  ///
  /// In pt, this message translates to:
  /// **'Restam {quantidade} caracteres'**
  String conversaRestam(int quantidade);

  /// No description provided for @conversaExcede.
  ///
  /// In pt, this message translates to:
  /// **'Excede o limite em {quantidade} caracteres'**
  String conversaExcede(int quantidade);

  /// No description provided for @conversaHoje.
  ///
  /// In pt, this message translates to:
  /// **'hoje'**
  String get conversaHoje;

  /// No description provided for @conversaOntem.
  ///
  /// In pt, this message translates to:
  /// **'ontem'**
  String get conversaOntem;

  /// No description provided for @conversaDia.
  ///
  /// In pt, this message translates to:
  /// **'{dia}'**
  String conversaDia(DateTime dia);

  /// No description provided for @conversaDiaComAno.
  ///
  /// In pt, this message translates to:
  /// **'{dia}'**
  String conversaDiaComAno(DateTime dia);

  /// No description provided for @conversaErroEnvioDadosInvalidos.
  ///
  /// In pt, this message translates to:
  /// **'A mensagem está vazia ou passa de 4000 caracteres. Ajuste o texto e tente de novo.'**
  String get conversaErroEnvioDadosInvalidos;

  /// No description provided for @conversaErroEnvioSessao.
  ///
  /// In pt, this message translates to:
  /// **'A sessão terminou. Entre de novo para enviar mensagens.'**
  String get conversaErroEnvioSessao;

  /// No description provided for @conversaErroEnvioMuitas.
  ///
  /// In pt, this message translates to:
  /// **'Muitas mensagens seguidas. Aguarde alguns segundos e tente de novo.'**
  String get conversaErroEnvioMuitas;

  /// No description provided for @conversaErroExclusaoSessao.
  ///
  /// In pt, this message translates to:
  /// **'A sessão terminou. Entre de novo para apagar mensagens.'**
  String get conversaErroExclusaoSessao;

  /// No description provided for @conversaErroExclusaoMuitas.
  ///
  /// In pt, this message translates to:
  /// **'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.'**
  String get conversaErroExclusaoMuitas;

  /// No description provided for @conversaAnexar.
  ///
  /// In pt, this message translates to:
  /// **'Anexar'**
  String get conversaAnexar;

  /// No description provided for @conversaRemoverAnexo.
  ///
  /// In pt, this message translates to:
  /// **'Remover'**
  String get conversaRemoverAnexo;

  /// No description provided for @conversaAnexoEnviando.
  ///
  /// In pt, this message translates to:
  /// **'{percentual} %'**
  String conversaAnexoEnviando(int percentual);

  /// No description provided for @conversaErroSeletor.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível abrir a seleção de arquivos. Tente de novo.'**
  String get conversaErroSeletor;

  /// No description provided for @conversaErroAnexoIndisponivel.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível ler “{nome}”. Confira se o arquivo ainda existe e tente de novo.'**
  String conversaErroAnexoIndisponivel(String nome);

  /// No description provided for @conversaErroAnexoGrande.
  ///
  /// In pt, this message translates to:
  /// **'“{nome}” passa de 25 MB. Remova o arquivo ou escolha um menor.'**
  String conversaErroAnexoGrande(String nome);

  /// No description provided for @conversaErroAnexoTipo.
  ///
  /// In pt, this message translates to:
  /// **'O tipo de “{nome}” não é aceito. Remova o arquivo e escolha outro.'**
  String conversaErroAnexoTipo(String nome);

  /// No description provided for @conversaErroAnexosDemais.
  ///
  /// In pt, this message translates to:
  /// **'Cada mensagem aceita até 10 arquivos. Remova alguns e tente de novo.'**
  String get conversaErroAnexosDemais;

  /// No description provided for @configuracoesTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Configurações'**
  String get configuracoesTitulo;

  /// No description provided for @configuracoesFechar.
  ///
  /// In pt, this message translates to:
  /// **'Fechar configurações'**
  String get configuracoesFechar;

  /// No description provided for @configuracoesAbaPerfil.
  ///
  /// In pt, this message translates to:
  /// **'Perfil'**
  String get configuracoesAbaPerfil;

  /// No description provided for @configuracoesAbaConta.
  ///
  /// In pt, this message translates to:
  /// **'Conta'**
  String get configuracoesAbaConta;

  /// No description provided for @configuracoesAbaAparencia.
  ///
  /// In pt, this message translates to:
  /// **'Aparência'**
  String get configuracoesAbaAparencia;

  /// No description provided for @configuracoesAbaAcessibilidade.
  ///
  /// In pt, this message translates to:
  /// **'Acessibilidade'**
  String get configuracoesAbaAcessibilidade;

  /// No description provided for @configuracoesAbaSobre.
  ///
  /// In pt, this message translates to:
  /// **'Sobre'**
  String get configuracoesAbaSobre;

  /// No description provided for @configuracoesAbaVoz.
  ///
  /// In pt, this message translates to:
  /// **'Voz'**
  String get configuracoesAbaVoz;

  /// No description provided for @configuracoesVozSaida.
  ///
  /// In pt, this message translates to:
  /// **'Saída'**
  String get configuracoesVozSaida;

  /// No description provided for @configuracoesVozSaidaDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Quem você ouve'**
  String get configuracoesVozSaidaDescricao;

  /// No description provided for @configuracoesVozEntrada.
  ///
  /// In pt, this message translates to:
  /// **'Entrada'**
  String get configuracoesVozEntrada;

  /// No description provided for @configuracoesVozEntradaDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Seu microfone'**
  String get configuracoesVozEntradaDescricao;

  /// No description provided for @configuracoesVozPadrao.
  ///
  /// In pt, this message translates to:
  /// **'Padrão do sistema'**
  String get configuracoesVozPadrao;

  /// No description provided for @configuracoesVozIndisponivel.
  ///
  /// In pt, this message translates to:
  /// **'{nome} (indisponível: a chamada usa o padrão do sistema)'**
  String configuracoesVozIndisponivel(String nome);

  /// No description provided for @configuracoesVozProcurando.
  ///
  /// In pt, this message translates to:
  /// **'Procurando os aparelhos…'**
  String get configuracoesVozProcurando;

  /// No description provided for @configuracoesVozSemMotor.
  ///
  /// In pt, this message translates to:
  /// **'A voz não está disponível nesta instalação.'**
  String get configuracoesVozSemMotor;

  /// No description provided for @configuracoesVozNaoListou.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível listar os aparelhos. Tente de novo.'**
  String get configuracoesVozNaoListou;

  /// No description provided for @configuracoesAparenciaNeutros.
  ///
  /// In pt, this message translates to:
  /// **'Neutros'**
  String get configuracoesAparenciaNeutros;

  /// No description provided for @configuracoesAparenciaQuentes.
  ///
  /// In pt, this message translates to:
  /// **'Quentes'**
  String get configuracoesAparenciaQuentes;

  /// No description provided for @configuracoesAparenciaFrios.
  ///
  /// In pt, this message translates to:
  /// **'Frios'**
  String get configuracoesAparenciaFrios;

  /// No description provided for @configuracoesAparenciaFundo.
  ///
  /// In pt, this message translates to:
  /// **'Fundo'**
  String get configuracoesAparenciaFundo;

  /// No description provided for @configuracoesAparenciaFundoDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Liso é o padrão. As estrelas param com Reduzir movimento'**
  String get configuracoesAparenciaFundoDescricao;

  /// No description provided for @configuracoesFundoLiso.
  ///
  /// In pt, this message translates to:
  /// **'Liso'**
  String get configuracoesFundoLiso;

  /// No description provided for @configuracoesFundoEstrelas.
  ///
  /// In pt, this message translates to:
  /// **'Estrelas'**
  String get configuracoesFundoEstrelas;

  /// No description provided for @configuracoesPerfilCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando perfil…'**
  String get configuracoesPerfilCarregando;

  /// No description provided for @configuracoesPerfilNome.
  ///
  /// In pt, this message translates to:
  /// **'Nome'**
  String get configuracoesPerfilNome;

  /// No description provided for @configuracoesPerfilPronomes.
  ///
  /// In pt, this message translates to:
  /// **'Pronomes'**
  String get configuracoesPerfilPronomes;

  /// No description provided for @configuracoesPerfilSobreMim.
  ///
  /// In pt, this message translates to:
  /// **'Sobre mim'**
  String get configuracoesPerfilSobreMim;

  /// No description provided for @configuracoesPerfilRecado.
  ///
  /// In pt, this message translates to:
  /// **'Recado'**
  String get configuracoesPerfilRecado;

  /// No description provided for @configuracoesPerfilEscolherEmojiDoRecado.
  ///
  /// In pt, this message translates to:
  /// **'Escolher o emoji do recado'**
  String get configuracoesPerfilEscolherEmojiDoRecado;

  /// No description provided for @configuracoesPerfilTirarEmojiDoRecado.
  ///
  /// In pt, this message translates to:
  /// **'Tirar o emoji do recado'**
  String get configuracoesPerfilTirarEmojiDoRecado;

  /// No description provided for @configuracoesPerfilCor.
  ///
  /// In pt, this message translates to:
  /// **'Cor do perfil (hexadecimal)'**
  String get configuracoesPerfilCor;

  /// No description provided for @configuracoesPerfilCorInvalida.
  ///
  /// In pt, this message translates to:
  /// **'A cor precisa ter seis dígitos hexadecimais, como #3a7bd5.'**
  String get configuracoesPerfilCorInvalida;

  /// No description provided for @configuracoesPerfilSalvar.
  ///
  /// In pt, this message translates to:
  /// **'Salvar'**
  String get configuracoesPerfilSalvar;

  /// No description provided for @configuracoesPerfilDescartar.
  ///
  /// In pt, this message translates to:
  /// **'Descartar'**
  String get configuracoesPerfilDescartar;

  /// No description provided for @configuracoesPerfilSalvo.
  ///
  /// In pt, this message translates to:
  /// **'Perfil salvo.'**
  String get configuracoesPerfilSalvo;

  /// No description provided for @configuracoesPerfilRestam.
  ///
  /// In pt, this message translates to:
  /// **'Restam {quantidade} caracteres'**
  String configuracoesPerfilRestam(int quantidade);

  /// No description provided for @configuracoesPerfilExcede.
  ///
  /// In pt, this message translates to:
  /// **'Excede o limite em {quantidade} caracteres'**
  String configuracoesPerfilExcede(int quantidade);

  /// No description provided for @configuracoesPerfilErroDadosInvalidos.
  ///
  /// In pt, this message translates to:
  /// **'O nome está vazio ou algum campo passa do limite. Ajuste o texto e tente de novo.'**
  String get configuracoesPerfilErroDadosInvalidos;

  /// No description provided for @configuracoesPerfilErroSessao.
  ///
  /// In pt, this message translates to:
  /// **'A sessão terminou. Entre de novo para salvar o perfil.'**
  String get configuracoesPerfilErroSessao;

  /// No description provided for @configuracoesPerfilErroMuitas.
  ///
  /// In pt, this message translates to:
  /// **'Muitos pedidos seguidos. Aguarde alguns segundos e tente de novo.'**
  String get configuracoesPerfilErroMuitas;

  /// No description provided for @configuracoesPerfilFoto.
  ///
  /// In pt, this message translates to:
  /// **'Foto de perfil'**
  String get configuracoesPerfilFoto;

  /// No description provided for @configuracoesPerfilTrocarFoto.
  ///
  /// In pt, this message translates to:
  /// **'Trocar foto'**
  String get configuracoesPerfilTrocarFoto;

  /// No description provided for @configuracoesPerfilRemoverFoto.
  ///
  /// In pt, this message translates to:
  /// **'Remover foto'**
  String get configuracoesPerfilRemoverFoto;

  /// No description provided for @configuracoesPerfilFotoOcupada.
  ///
  /// In pt, this message translates to:
  /// **'Atualizando a foto…'**
  String get configuracoesPerfilFotoOcupada;

  /// No description provided for @configuracoesPerfilFiltroDeImagens.
  ///
  /// In pt, this message translates to:
  /// **'Imagens'**
  String get configuracoesPerfilFiltroDeImagens;

  /// No description provided for @configuracoesFotoTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Enquadrar a foto'**
  String get configuracoesFotoTitulo;

  /// No description provided for @configuracoesFotoEnquadramento.
  ///
  /// In pt, this message translates to:
  /// **'Enquadramento da foto'**
  String get configuracoesFotoEnquadramento;

  /// No description provided for @configuracoesFotoAproximar.
  ///
  /// In pt, this message translates to:
  /// **'Aproximar'**
  String get configuracoesFotoAproximar;

  /// No description provided for @configuracoesFotoAfastar.
  ///
  /// In pt, this message translates to:
  /// **'Afastar'**
  String get configuracoesFotoAfastar;

  /// No description provided for @configuracoesFotoErroGrande.
  ///
  /// In pt, this message translates to:
  /// **'A imagem é grande ou longa demais. Escolha um arquivo de até 9 MB ou uma animação mais curta.'**
  String get configuracoesFotoErroGrande;

  /// No description provided for @configuracoesFotoErroFormato.
  ///
  /// In pt, this message translates to:
  /// **'Esse arquivo não é uma imagem compatível. Use JPEG, PNG, GIF ou WebP.'**
  String get configuracoesFotoErroFormato;

  /// No description provided for @configuracoesFotoErroImagem.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível ler essa imagem. Escolha outro arquivo.'**
  String get configuracoesFotoErroImagem;

  /// No description provided for @configuracoesFotoErroArquivo.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível abrir o arquivo. Confira se ele ainda existe e tente de novo.'**
  String get configuracoesFotoErroArquivo;

  /// No description provided for @configuracoesFotoErroEnquadramento.
  ///
  /// In pt, this message translates to:
  /// **'O enquadramento ficou fora da imagem. Escolha a foto de novo.'**
  String get configuracoesFotoErroEnquadramento;

  /// No description provided for @configuracoesBannerRotulo.
  ///
  /// In pt, this message translates to:
  /// **'Banner'**
  String get configuracoesBannerRotulo;

  /// No description provided for @configuracoesBannerTrocar.
  ///
  /// In pt, this message translates to:
  /// **'Trocar banner'**
  String get configuracoesBannerTrocar;

  /// No description provided for @configuracoesBannerAjustar.
  ///
  /// In pt, this message translates to:
  /// **'Ajustar'**
  String get configuracoesBannerAjustar;

  /// No description provided for @configuracoesBannerRemover.
  ///
  /// In pt, this message translates to:
  /// **'Remover banner'**
  String get configuracoesBannerRemover;

  /// No description provided for @configuracoesBannerOcupado.
  ///
  /// In pt, this message translates to:
  /// **'Atualizando o banner…'**
  String get configuracoesBannerOcupado;

  /// No description provided for @configuracoesBannerTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Ajustar o banner'**
  String get configuracoesBannerTitulo;

  /// No description provided for @configuracoesBannerZoom.
  ///
  /// In pt, this message translates to:
  /// **'Zoom'**
  String get configuracoesBannerZoom;

  /// No description provided for @configuracoesBannerPosicao.
  ///
  /// In pt, this message translates to:
  /// **'Posição vertical'**
  String get configuracoesBannerPosicao;

  /// No description provided for @configuracoesBannerTopo.
  ///
  /// In pt, this message translates to:
  /// **'Mostrar mais o topo'**
  String get configuracoesBannerTopo;

  /// No description provided for @configuracoesBannerBase.
  ///
  /// In pt, this message translates to:
  /// **'Mostrar mais a base'**
  String get configuracoesBannerBase;

  /// No description provided for @configuracoesBannerAplicar.
  ///
  /// In pt, this message translates to:
  /// **'Aplicar'**
  String get configuracoesBannerAplicar;

  /// No description provided for @configuracoesContaCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando conta…'**
  String get configuracoesContaCarregando;

  /// No description provided for @configuracoesContaUsuario.
  ///
  /// In pt, this message translates to:
  /// **'Nome de usuário'**
  String get configuracoesContaUsuario;

  /// No description provided for @configuracoesContaEmail.
  ///
  /// In pt, this message translates to:
  /// **'E-mail'**
  String get configuracoesContaEmail;

  /// No description provided for @configuracoesContaVerificacao.
  ///
  /// In pt, this message translates to:
  /// **'Verificação'**
  String get configuracoesContaVerificacao;

  /// No description provided for @configuracoesContaConferido.
  ///
  /// In pt, this message translates to:
  /// **'E-mail conferido'**
  String get configuracoesContaConferido;

  /// No description provided for @configuracoesContaNaoConferido.
  ///
  /// In pt, this message translates to:
  /// **'E-mail não conferido'**
  String get configuracoesContaNaoConferido;

  /// No description provided for @configuracoesContaDesde.
  ///
  /// In pt, this message translates to:
  /// **'Membro desde'**
  String get configuracoesContaDesde;

  /// No description provided for @configuracoesContaDesdeData.
  ///
  /// In pt, this message translates to:
  /// **'{data}'**
  String configuracoesContaDesdeData(DateTime data);

  /// No description provided for @configuracoesAcessibilidadeFonte.
  ///
  /// In pt, this message translates to:
  /// **'Tamanho da fonte das mensagens'**
  String get configuracoesAcessibilidadeFonte;

  /// No description provided for @configuracoesAcessibilidadeFonteDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Muda só o texto das mensagens na conversa'**
  String get configuracoesAcessibilidadeFonteDescricao;

  /// No description provided for @configuracoesFontePequena.
  ///
  /// In pt, this message translates to:
  /// **'Pequena'**
  String get configuracoesFontePequena;

  /// No description provided for @configuracoesFontePadrao.
  ///
  /// In pt, this message translates to:
  /// **'Padrão'**
  String get configuracoesFontePadrao;

  /// No description provided for @configuracoesFonteGrande.
  ///
  /// In pt, this message translates to:
  /// **'Grande'**
  String get configuracoesFonteGrande;

  /// No description provided for @configuracoesFonteMaior.
  ///
  /// In pt, this message translates to:
  /// **'Maior'**
  String get configuracoesFonteMaior;

  /// No description provided for @configuracoesAcessibilidadeDensidade.
  ///
  /// In pt, this message translates to:
  /// **'Densidade das mensagens'**
  String get configuracoesAcessibilidadeDensidade;

  /// No description provided for @configuracoesAcessibilidadeDensidadeDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Espaço entre uma mensagem e a seguinte'**
  String get configuracoesAcessibilidadeDensidadeDescricao;

  /// No description provided for @configuracoesDensidadeCompacta.
  ///
  /// In pt, this message translates to:
  /// **'Compacta'**
  String get configuracoesDensidadeCompacta;

  /// No description provided for @configuracoesDensidadeConfortavel.
  ///
  /// In pt, this message translates to:
  /// **'Confortável'**
  String get configuracoesDensidadeConfortavel;

  /// No description provided for @configuracoesDensidadeEspacosa.
  ///
  /// In pt, this message translates to:
  /// **'Espaçosa'**
  String get configuracoesDensidadeEspacosa;

  /// No description provided for @configuracoesAcessibilidadeAltoContraste.
  ///
  /// In pt, this message translates to:
  /// **'Alto contraste'**
  String get configuracoesAcessibilidadeAltoContraste;

  /// No description provided for @configuracoesAcessibilidadeAltoContrasteDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Clareia textos e bordas em todas as telas'**
  String get configuracoesAcessibilidadeAltoContrasteDescricao;

  /// No description provided for @configuracoesAcessibilidadeReduzirMovimento.
  ///
  /// In pt, this message translates to:
  /// **'Reduzir movimento'**
  String get configuracoesAcessibilidadeReduzirMovimento;

  /// No description provided for @configuracoesAcessibilidadeReduzirMovimentoDescricao.
  ///
  /// In pt, this message translates to:
  /// **'Desliga cascatas, pulsos e transições'**
  String get configuracoesAcessibilidadeReduzirMovimentoDescricao;

  /// No description provided for @configuracoesSobreVersao.
  ///
  /// In pt, this message translates to:
  /// **'Versão'**
  String get configuracoesSobreVersao;

  /// No description provided for @buscaTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Buscar mensagens'**
  String get buscaTitulo;

  /// No description provided for @buscaAtalho.
  ///
  /// In pt, this message translates to:
  /// **'Ctrl+F'**
  String get buscaAtalho;

  /// No description provided for @buscaRotuloDoCampo.
  ///
  /// In pt, this message translates to:
  /// **'Termo da busca'**
  String get buscaRotuloDoCampo;

  /// No description provided for @buscaOciosa.
  ///
  /// In pt, this message translates to:
  /// **'Digite ao menos dois caracteres para buscar nas mensagens das suas constelações.'**
  String get buscaOciosa;

  /// No description provided for @buscaLonga.
  ///
  /// In pt, this message translates to:
  /// **'O termo passa de {limite} caracteres. Encurte o texto para buscar.'**
  String buscaLonga(int limite);

  /// No description provided for @buscaBuscando.
  ///
  /// In pt, this message translates to:
  /// **'Buscando…'**
  String get buscaBuscando;

  /// No description provided for @buscaVazia.
  ///
  /// In pt, this message translates to:
  /// **'Nenhuma mensagem encontrada para “{termo}”.'**
  String buscaVazia(String termo);

  /// No description provided for @buscaAchados.
  ///
  /// In pt, this message translates to:
  /// **'{quantidade, plural, =1{1 mensagem encontrada} other{{quantidade} mensagens encontradas}}'**
  String buscaAchados(int quantidade);

  /// No description provided for @buscaLocal.
  ///
  /// In pt, this message translates to:
  /// **'# {canal} · {constelacao}'**
  String buscaLocal(String canal, String constelacao);

  /// No description provided for @buscaQuando.
  ///
  /// In pt, this message translates to:
  /// **'{dia}, {hora}'**
  String buscaQuando(String dia, String hora);

  /// No description provided for @buscaRotuloDoAchado.
  ///
  /// In pt, this message translates to:
  /// **'{autor}, canal {canal} da constelação {constelacao}, {quando}: {trecho}'**
  String buscaRotuloDoAchado(String autor, String canal, String constelacao, String quando, String trecho);

  /// No description provided for @conversaFixar.
  ///
  /// In pt, this message translates to:
  /// **'Fixar mensagem'**
  String get conversaFixar;

  /// No description provided for @conversaDesafixar.
  ///
  /// In pt, this message translates to:
  /// **'Desafixar mensagem'**
  String get conversaDesafixar;

  /// No description provided for @conversaFixada.
  ///
  /// In pt, this message translates to:
  /// **'fixada'**
  String get conversaFixada;

  /// No description provided for @conversaErroFixarSemPermissao.
  ///
  /// In pt, this message translates to:
  /// **'Você não tem permissão para fixar esta mensagem.'**
  String get conversaErroFixarSemPermissao;

  /// No description provided for @conversaErroDesafixarSemPermissao.
  ///
  /// In pt, this message translates to:
  /// **'Você não tem permissão para desafixar esta mensagem.'**
  String get conversaErroDesafixarSemPermissao;

  /// No description provided for @conversaErroFixacaoSessao.
  ///
  /// In pt, this message translates to:
  /// **'A sessão terminou. Entre de novo para fixar mensagens.'**
  String get conversaErroFixacaoSessao;

  /// No description provided for @conversaErroFixacaoMuitas.
  ///
  /// In pt, this message translates to:
  /// **'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.'**
  String get conversaErroFixacaoMuitas;

  /// No description provided for @fixadasTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Mensagens fixadas'**
  String get fixadasTitulo;

  /// No description provided for @fixadasCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Buscando as mensagens fixadas…'**
  String get fixadasCarregando;

  /// No description provided for @fixadasVazia.
  ///
  /// In pt, this message translates to:
  /// **'Nada fixado neste canal ainda.'**
  String get fixadasVazia;

  /// No description provided for @fixadasQuando.
  ///
  /// In pt, this message translates to:
  /// **'{dia}, {hora}'**
  String fixadasQuando(String dia, String hora);

  /// No description provided for @fixadasRotuloDaLinha.
  ///
  /// In pt, this message translates to:
  /// **'{autor}, {quando}: {trecho}'**
  String fixadasRotuloDaLinha(String autor, String quando, String trecho);

  /// No description provided for @seletorAbrir.
  ///
  /// In pt, this message translates to:
  /// **'GIF e figurinhas'**
  String get seletorAbrir;

  /// No description provided for @seletorTitulo.
  ///
  /// In pt, this message translates to:
  /// **'GIF e figurinhas'**
  String get seletorTitulo;

  /// No description provided for @seletorAbaGif.
  ///
  /// In pt, this message translates to:
  /// **'GIF'**
  String get seletorAbaGif;

  /// No description provided for @seletorAbaFigurinhas.
  ///
  /// In pt, this message translates to:
  /// **'Figurinhas'**
  String get seletorAbaFigurinhas;

  /// No description provided for @seletorRotuloDoCampo.
  ///
  /// In pt, this message translates to:
  /// **'Buscar GIFs'**
  String get seletorRotuloDoCampo;

  /// No description provided for @seletorCarregando.
  ///
  /// In pt, this message translates to:
  /// **'Carregando…'**
  String get seletorCarregando;

  /// No description provided for @seletorGifsSemDestaques.
  ///
  /// In pt, this message translates to:
  /// **'Nenhum GIF em destaque agora.'**
  String get seletorGifsSemDestaques;

  /// No description provided for @seletorGifsVazio.
  ///
  /// In pt, this message translates to:
  /// **'Nenhum GIF encontrado para “{termo}”.'**
  String seletorGifsVazio(String termo);

  /// No description provided for @seletorSemFigurinhas.
  ///
  /// In pt, this message translates to:
  /// **'Esta constelação ainda não tem figurinhas.'**
  String get seletorSemFigurinhas;

  /// No description provided for @seletorMais.
  ///
  /// In pt, this message translates to:
  /// **'Mostrar mais'**
  String get seletorMais;

  /// No description provided for @seletorIndisponivel.
  ///
  /// In pt, this message translates to:
  /// **'Os GIFs não estão disponíveis neste servidor.'**
  String get seletorIndisponivel;

  /// No description provided for @emojiAbrir.
  ///
  /// In pt, this message translates to:
  /// **'Emojis'**
  String get emojiAbrir;

  /// No description provided for @emojiTitulo.
  ///
  /// In pt, this message translates to:
  /// **'Emojis'**
  String get emojiTitulo;

  /// No description provided for @emojiRotuloDoCampo.
  ///
  /// In pt, this message translates to:
  /// **'Buscar emoji'**
  String get emojiRotuloDoCampo;

  /// No description provided for @emojiNadaCom.
  ///
  /// In pt, this message translates to:
  /// **'Nenhum emoji encontrado para “{termo}”.'**
  String emojiNadaCom(String termo);

  /// No description provided for @emojiCategoriaRecentes.
  ///
  /// In pt, this message translates to:
  /// **'Recentes'**
  String get emojiCategoriaRecentes;

  /// No description provided for @emojiCategoriaRostos.
  ///
  /// In pt, this message translates to:
  /// **'Rostos'**
  String get emojiCategoriaRostos;

  /// No description provided for @emojiCategoriaPessoas.
  ///
  /// In pt, this message translates to:
  /// **'Pessoas'**
  String get emojiCategoriaPessoas;

  /// No description provided for @emojiCategoriaNatureza.
  ///
  /// In pt, this message translates to:
  /// **'Natureza'**
  String get emojiCategoriaNatureza;

  /// No description provided for @emojiCategoriaComida.
  ///
  /// In pt, this message translates to:
  /// **'Comida'**
  String get emojiCategoriaComida;

  /// No description provided for @emojiCategoriaAtividades.
  ///
  /// In pt, this message translates to:
  /// **'Atividades'**
  String get emojiCategoriaAtividades;

  /// No description provided for @emojiCategoriaViagem.
  ///
  /// In pt, this message translates to:
  /// **'Viagem'**
  String get emojiCategoriaViagem;

  /// No description provided for @emojiCategoriaObjetos.
  ///
  /// In pt, this message translates to:
  /// **'Objetos'**
  String get emojiCategoriaObjetos;

  /// No description provided for @emojiCategoriaSimbolos.
  ///
  /// In pt, this message translates to:
  /// **'Símbolos'**
  String get emojiCategoriaSimbolos;
}

class _TextosDelegate extends LocalizationsDelegate<Textos> {
  const _TextosDelegate();

  @override
  Future<Textos> load(Locale locale) {
    return SynchronousFuture<Textos>(lookupTextos(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_TextosDelegate old) => false;
}

Textos lookupTextos(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'pt':
      return TextosPt();
  }

  throw FlutterError(
    'Textos.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
