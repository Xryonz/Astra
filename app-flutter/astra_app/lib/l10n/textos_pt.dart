// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'textos.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class TextosPt extends Textos {
  TextosPt([String locale = 'pt']) : super(locale);

  @override
  String get aplicativoTitulo => 'Astra';

  @override
  String get aplicativoConectando => 'Conectando…';

  @override
  String get entradaEmail => 'E-mail';

  @override
  String get entradaSenha => 'Senha';

  @override
  String get entradaEntrar => 'Entrar';

  @override
  String get entradaEntrando => 'Entrando…';

  @override
  String get entradaErroDadosInvalidos => 'O e-mail informado não é válido. Confira e tente de novo.';

  @override
  String get entradaErroCredenciais => 'E-mail ou senha incorretos. Confira os dados e tente de novo.';

  @override
  String get entradaErroMuitasTentativas => 'Muitas tentativas seguidas. Aguarde 15 minutos e tente de novo.';

  @override
  String get entradaErroSemConexao => 'Não foi possível alcançar o servidor. Confira a conexão e tente de novo.';

  @override
  String get entradaErroServidor => 'O servidor não respondeu como esperado. Tente de novo em instantes.';

  @override
  String get falhaTentarDeNovo => 'Tentar de novo';

  @override
  String get telaInicialDicaMembros => 'Toque de novo para ver os membros';

  @override
  String get telaInicialDicaCanais => 'Toque de novo para ver os canais';

  @override
  String get telaInicialCarregando => 'Carregando constelações…';

  @override
  String get telaInicialVazia => 'Você ainda não participa de nenhuma constelação.';

  @override
  String barraMembros(int membros, int online) {
    String _temp0 = intl.Intl.pluralLogic(
      membros,
      locale: localeName,
      other: '$membros membros',
      one: '1 membro',
    );
    return '$_temp0 · $online online';
  }

  @override
  String barraConectadoComo(String nome) {
    return 'Conectado como $nome';
  }

  @override
  String get barraConectado => 'Conectado';

  @override
  String get barraSair => 'Sair';

  @override
  String get canaisTitulo => 'Canais';

  @override
  String get canaisVazio => 'Esta constelação ainda não tem canais.';

  @override
  String canaisRotuloDeVoz(String nome) {
    return 'Canal de voz $nome';
  }

  @override
  String canaisRotuloDeTexto(String nome) {
    return 'Canal de texto $nome';
  }

  @override
  String canaisItemDeVoz(String nome) {
    return 'voz · $nome';
  }

  @override
  String canaisRotuloDeVozComPessoas(String nome, String pessoas) {
    return 'Canal de voz $nome, com $pessoas';
  }

  @override
  String get canaisPessoaDesconhecida => 'Pessoa desconhecida';

  @override
  String canaisPessoaComEstado(String nome, String estados) {
    return '$nome ($estados)';
  }

  @override
  String get canaisEstadoFalando => 'falando';

  @override
  String get canaisEstadoMudo => 'mudo';

  @override
  String get canaisEstadoSemOuvir => 'sem ouvir';

  @override
  String get vozSalaDesconhecida => 'Sala de voz';

  @override
  String get vozEntrando => 'Entrando…';

  @override
  String get vozConectado => 'Conectado';

  @override
  String get vozReconectando => 'Reconectando…';

  @override
  String get vozFalhaSemMotor => 'O motor de voz não foi encontrado neste computador.';

  @override
  String get vozFalhaSemCredencial =>
      'Não foi possível obter a permissão para entrar. Toque no canal para tentar de novo.';

  @override
  String get vozFalhaNaoEntrou => 'Não foi possível entrar na sala. Toque no canal para tentar de novo.';

  @override
  String get vozFalhaSemResposta => 'A sala não respondeu. Toque no canal para tentar de novo.';

  @override
  String get vozFalhaEncerrada => 'A chamada foi encerrada. Toque no canal para entrar de novo.';

  @override
  String get vozFalhaNaoVoltou => 'Não foi possível reconectar à sala. Toque no canal para tentar de novo.';

  @override
  String get vozSilenciarMicrofone => 'Silenciar microfone';

  @override
  String get vozReativarMicrofone => 'Reativar microfone';

  @override
  String get vozEnsurdecer => 'Ensurdecer';

  @override
  String get vozVoltarAOuvir => 'Voltar a ouvir';

  @override
  String get vozSairDaChamada => 'Sair da chamada';

  @override
  String get membrosTitulo => 'Membros';

  @override
  String get membrosCarregando => 'Carregando membros…';

  @override
  String membrosRotuloOnline(String nome) {
    return '$nome, online';
  }

  @override
  String membrosRotuloOffline(String nome) {
    return '$nome, offline';
  }

  @override
  String get sussurrosTitulo => 'Sussurros';

  @override
  String get sussurrosCarregando => 'Carregando sussurros…';

  @override
  String get sussurrosVazio => 'Você ainda não tem sussurros.';

  @override
  String get sussurrosRecusado => 'Não é possível conversar com essa pessoa.';

  @override
  String sussurrosRotulo(String nome) {
    return 'Sussurro com $nome';
  }

  @override
  String colunaVoltarPara(String destino) {
    return 'Voltar para $destino';
  }

  @override
  String get presencaOnline => 'online';

  @override
  String get presencaAusente => 'ausente';

  @override
  String get presencaNaoPerturbe => 'não perturbe';

  @override
  String get presencaOffline => 'offline';

  @override
  String get perfilCarregando => 'Carregando perfil…';

  @override
  String get perfilCargos => 'Cargos';

  @override
  String get perfilSussurrar => 'Sussurrar';

  @override
  String perfilAmigosEmComum(int quantidade) {
    String _temp0 = intl.Intl.pluralLogic(
      quantidade,
      locale: localeName,
      other: '$quantidade amigos em comum',
      one: '1 amigo em comum',
    );
    return '$_temp0';
  }

  @override
  String perfilConstelacoesEmComum(int quantidade) {
    String _temp0 = intl.Intl.pluralLogic(
      quantidade,
      locale: localeName,
      other: '$quantidade constelações em comum',
      one: '1 constelação em comum',
    );
    return '$_temp0';
  }

  @override
  String perfilDesde(DateTime data) {
    final intl.DateFormat dataDateFormat = intl.DateFormat('MMMM \'de\' y', localeName);
    final String dataString = dataDateFormat.format(data);

    return 'nas estrelas desde $dataString';
  }

  @override
  String get conversaResponder => 'Responder';

  @override
  String get conversaEditar => 'Editar';

  @override
  String get conversaApagar => 'Apagar';

  @override
  String get conversaApagarTitulo => 'Apagar mensagem';

  @override
  String get conversaApagarTexto => 'Ela some para todos e não pode ser desfeita.';

  @override
  String get conversaCarregando => 'Carregando mensagens…';

  @override
  String get conversaCarregandoAnteriores => 'Carregando mensagens anteriores…';

  @override
  String get conversaVazia => 'Esta conversa ainda não tem mensagens.';

  @override
  String conversaDica(String nome) {
    return 'Escreva em #$nome…';
  }

  @override
  String conversaDicaSussurro(String nome) {
    return 'Escreva para $nome…';
  }

  @override
  String get conversaEnviar => 'Enviar';

  @override
  String get conversaSalvar => 'Salvar';

  @override
  String get conversaEditando => 'Editando mensagem';

  @override
  String conversaRespondendoA(String autor) {
    return 'Respondendo a $autor';
  }

  @override
  String conversaEmRespostaA(String autor, String resumo) {
    return 'Em resposta a $autor: $resumo';
  }

  @override
  String get conversaOriginalApagado => 'Mensagem apagada';

  @override
  String get conversaOriginalImagem => 'Imagem';

  @override
  String get conversaOriginalGif => 'GIF';

  @override
  String get conversaOriginalArquivo => 'Arquivo';

  @override
  String get conversaIrParaOriginal => 'Ir para a mensagem original';

  @override
  String get conversaCancelar => 'Cancelar';

  @override
  String get conversaEditada => 'editada';

  @override
  String get anexoSemNome => 'Anexo';

  @override
  String anexoImagem(String nome) {
    return 'Imagem $nome';
  }

  @override
  String anexoGif(String nome) {
    return 'GIF $nome';
  }

  @override
  String get anexoGifSelo => 'GIF';

  @override
  String anexoReproduzir(String nome) {
    return 'Reproduzir $nome';
  }

  @override
  String anexoParar(String nome) {
    return 'Parar $nome';
  }

  @override
  String get anexoImagemIndisponivel => 'Imagem indisponível';

  @override
  String anexoArquivo(String nome) {
    return 'Arquivo $nome';
  }

  @override
  String anexoArquivoComTamanho(String nome, String tamanho) {
    return 'Arquivo $nome, $tamanho';
  }

  @override
  String anexoBytes(int valor) {
    final intl.NumberFormat valorNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String valorString = valorNumberFormat.format(valor);

    return '$valorString B';
  }

  @override
  String anexoKilobytes(double valor) {
    final intl.NumberFormat valorNumberFormat = intl.NumberFormat.decimalPatternDigits(
      locale: localeName,
      decimalDigits: 1,
    );
    final String valorString = valorNumberFormat.format(valor);

    return '$valorString KB';
  }

  @override
  String anexoMegabytes(double valor) {
    final intl.NumberFormat valorNumberFormat = intl.NumberFormat.decimalPatternDigits(
      locale: localeName,
      decimalDigits: 1,
    );
    final String valorString = valorNumberFormat.format(valor);

    return '$valorString MB';
  }

  @override
  String conversaRestam(int quantidade) {
    return 'Restam $quantidade caracteres';
  }

  @override
  String conversaExcede(int quantidade) {
    return 'Excede o limite em $quantidade caracteres';
  }

  @override
  String get conversaHoje => 'hoje';

  @override
  String get conversaOntem => 'ontem';

  @override
  String conversaDia(DateTime dia) {
    final intl.DateFormat diaDateFormat = intl.DateFormat('d \'de\' MMMM', localeName);
    final String diaString = diaDateFormat.format(dia);

    return '$diaString';
  }

  @override
  String conversaDiaComAno(DateTime dia) {
    final intl.DateFormat diaDateFormat = intl.DateFormat('d \'de\' MMMM \'de\' y', localeName);
    final String diaString = diaDateFormat.format(dia);

    return '$diaString';
  }

  @override
  String get conversaErroEnvioDadosInvalidos =>
      'A mensagem está vazia ou passa de 4000 caracteres. Ajuste o texto e tente de novo.';

  @override
  String get conversaErroEnvioSessao => 'A sessão terminou. Entre de novo para enviar mensagens.';

  @override
  String get conversaErroEnvioMuitas => 'Muitas mensagens seguidas. Aguarde alguns segundos e tente de novo.';

  @override
  String get conversaErroExclusaoSessao => 'A sessão terminou. Entre de novo para apagar mensagens.';

  @override
  String get conversaErroExclusaoMuitas => 'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.';

  @override
  String get conversaAnexar => 'Anexar';

  @override
  String get conversaRemoverAnexo => 'Remover';

  @override
  String conversaAnexoEnviando(int percentual) {
    return '$percentual %';
  }

  @override
  String get conversaErroSeletor => 'Não foi possível abrir a seleção de arquivos. Tente de novo.';

  @override
  String conversaErroAnexoIndisponivel(String nome) {
    return 'Não foi possível ler “$nome”. Confira se o arquivo ainda existe e tente de novo.';
  }

  @override
  String conversaErroAnexoGrande(String nome) {
    return '“$nome” passa de 25 MB. Remova o arquivo ou escolha um menor.';
  }

  @override
  String conversaErroAnexoTipo(String nome) {
    return 'O tipo de “$nome” não é aceito. Remova o arquivo e escolha outro.';
  }

  @override
  String get conversaErroAnexosDemais => 'Cada mensagem aceita até 10 arquivos. Remova alguns e tente de novo.';

  @override
  String get configuracoesTitulo => 'Configurações';

  @override
  String get configuracoesFechar => 'Fechar configurações';

  @override
  String get configuracoesAbaPerfil => 'Perfil';

  @override
  String get configuracoesAbaConta => 'Conta';

  @override
  String get configuracoesAbaAparencia => 'Aparência';

  @override
  String get configuracoesAbaAcessibilidade => 'Acessibilidade';

  @override
  String get configuracoesAbaSobre => 'Sobre';

  @override
  String get configuracoesAbaVoz => 'Voz';

  @override
  String get configuracoesVozSaida => 'Saída';

  @override
  String get configuracoesVozSaidaDescricao => 'Quem você ouve';

  @override
  String get configuracoesVozEntrada => 'Entrada';

  @override
  String get configuracoesVozEntradaDescricao => 'Seu microfone';

  @override
  String get configuracoesVozPadrao => 'Padrão do sistema';

  @override
  String configuracoesVozIndisponivel(String nome) {
    return '$nome (indisponível: a chamada usa o padrão do sistema)';
  }

  @override
  String get configuracoesVozProcurando => 'Procurando os aparelhos…';

  @override
  String get configuracoesVozSemMotor => 'A voz não está disponível nesta instalação.';

  @override
  String get configuracoesVozNaoListou => 'Não foi possível listar os aparelhos. Tente de novo.';

  @override
  String get configuracoesAparenciaNeutros => 'Neutros';

  @override
  String get configuracoesAparenciaQuentes => 'Quentes';

  @override
  String get configuracoesAparenciaFrios => 'Frios';

  @override
  String get configuracoesAparenciaFundo => 'Fundo';

  @override
  String get configuracoesAparenciaFundoDescricao => 'Liso é o padrão. As estrelas param com Reduzir movimento';

  @override
  String get configuracoesFundoLiso => 'Liso';

  @override
  String get configuracoesFundoEstrelas => 'Estrelas';

  @override
  String get configuracoesPerfilCarregando => 'Carregando perfil…';

  @override
  String get configuracoesPerfilNome => 'Nome';

  @override
  String get configuracoesPerfilPronomes => 'Pronomes';

  @override
  String get configuracoesPerfilSobreMim => 'Sobre mim';

  @override
  String get configuracoesPerfilRecado => 'Recado';

  @override
  String get configuracoesPerfilEscolherEmojiDoRecado => 'Escolher o emoji do recado';

  @override
  String get configuracoesPerfilTirarEmojiDoRecado => 'Tirar o emoji do recado';

  @override
  String get configuracoesPerfilCor => 'Cor do perfil (hexadecimal)';

  @override
  String get configuracoesPerfilCorInvalida => 'A cor precisa ter seis dígitos hexadecimais, como #3a7bd5.';

  @override
  String get configuracoesPerfilSalvar => 'Salvar';

  @override
  String get configuracoesPerfilDescartar => 'Descartar';

  @override
  String get configuracoesPerfilSalvo => 'Perfil salvo.';

  @override
  String configuracoesPerfilRestam(int quantidade) {
    return 'Restam $quantidade caracteres';
  }

  @override
  String configuracoesPerfilExcede(int quantidade) {
    return 'Excede o limite em $quantidade caracteres';
  }

  @override
  String get configuracoesPerfilErroDadosInvalidos =>
      'O nome está vazio ou algum campo passa do limite. Ajuste o texto e tente de novo.';

  @override
  String get configuracoesPerfilErroSessao => 'A sessão terminou. Entre de novo para salvar o perfil.';

  @override
  String get configuracoesPerfilErroMuitas => 'Muitos pedidos seguidos. Aguarde alguns segundos e tente de novo.';

  @override
  String get configuracoesPerfilFoto => 'Foto de perfil';

  @override
  String get configuracoesPerfilTrocarFoto => 'Trocar foto';

  @override
  String get configuracoesPerfilRemoverFoto => 'Remover foto';

  @override
  String get configuracoesPerfilFotoOcupada => 'Atualizando a foto…';

  @override
  String get configuracoesPerfilFiltroDeImagens => 'Imagens';

  @override
  String get configuracoesFotoTitulo => 'Enquadrar a foto';

  @override
  String get configuracoesFotoEnquadramento => 'Enquadramento da foto';

  @override
  String get configuracoesFotoAproximar => 'Aproximar';

  @override
  String get configuracoesFotoAfastar => 'Afastar';

  @override
  String get configuracoesFotoErroGrande =>
      'A imagem é grande ou longa demais. Escolha um arquivo de até 9 MB ou uma animação mais curta.';

  @override
  String get configuracoesFotoErroFormato => 'Esse arquivo não é uma imagem compatível. Use JPEG, PNG, GIF ou WebP.';

  @override
  String get configuracoesFotoErroImagem => 'Não foi possível ler essa imagem. Escolha outro arquivo.';

  @override
  String get configuracoesFotoErroArquivo =>
      'Não foi possível abrir o arquivo. Confira se ele ainda existe e tente de novo.';

  @override
  String get configuracoesFotoErroEnquadramento => 'O enquadramento ficou fora da imagem. Escolha a foto de novo.';

  @override
  String get configuracoesBannerRotulo => 'Banner';

  @override
  String get configuracoesBannerTrocar => 'Trocar banner';

  @override
  String get configuracoesBannerAjustar => 'Ajustar';

  @override
  String get configuracoesBannerRemover => 'Remover banner';

  @override
  String get configuracoesBannerOcupado => 'Atualizando o banner…';

  @override
  String get configuracoesBannerTitulo => 'Ajustar o banner';

  @override
  String get configuracoesBannerZoom => 'Zoom';

  @override
  String get configuracoesBannerPosicao => 'Posição vertical';

  @override
  String get configuracoesBannerTopo => 'Mostrar mais o topo';

  @override
  String get configuracoesBannerBase => 'Mostrar mais a base';

  @override
  String get configuracoesBannerAplicar => 'Aplicar';

  @override
  String get configuracoesContaCarregando => 'Carregando conta…';

  @override
  String get configuracoesContaUsuario => 'Nome de usuário';

  @override
  String get configuracoesContaEmail => 'E-mail';

  @override
  String get configuracoesContaVerificacao => 'Verificação';

  @override
  String get configuracoesContaConferido => 'E-mail conferido';

  @override
  String get configuracoesContaNaoConferido => 'E-mail não conferido';

  @override
  String get configuracoesContaDesde => 'Membro desde';

  @override
  String configuracoesContaDesdeData(DateTime data) {
    final intl.DateFormat dataDateFormat = intl.DateFormat('MMMM \'de\' y', localeName);
    final String dataString = dataDateFormat.format(data);

    return '$dataString';
  }

  @override
  String get configuracoesAcessibilidadeFonte => 'Tamanho da fonte das mensagens';

  @override
  String get configuracoesAcessibilidadeFonteDescricao => 'Muda só o texto das mensagens na conversa';

  @override
  String get configuracoesFontePequena => 'Pequena';

  @override
  String get configuracoesFontePadrao => 'Padrão';

  @override
  String get configuracoesFonteGrande => 'Grande';

  @override
  String get configuracoesFonteMaior => 'Maior';

  @override
  String get configuracoesAcessibilidadeDensidade => 'Densidade das mensagens';

  @override
  String get configuracoesAcessibilidadeDensidadeDescricao => 'Espaço entre uma mensagem e a seguinte';

  @override
  String get configuracoesDensidadeCompacta => 'Compacta';

  @override
  String get configuracoesDensidadeConfortavel => 'Confortável';

  @override
  String get configuracoesDensidadeEspacosa => 'Espaçosa';

  @override
  String get configuracoesAcessibilidadeAltoContraste => 'Alto contraste';

  @override
  String get configuracoesAcessibilidadeAltoContrasteDescricao => 'Clareia textos e bordas em todas as telas';

  @override
  String get configuracoesAcessibilidadeReduzirMovimento => 'Reduzir movimento';

  @override
  String get configuracoesAcessibilidadeReduzirMovimentoDescricao => 'Desliga cascatas, pulsos e transições';

  @override
  String get configuracoesSobreVersao => 'Versão';

  @override
  String get buscaTitulo => 'Buscar mensagens';

  @override
  String get buscaAtalho => 'Ctrl+F';

  @override
  String get buscaRotuloDoCampo => 'Termo da busca';

  @override
  String get buscaOciosa => 'Digite ao menos dois caracteres para buscar nas mensagens das suas constelações.';

  @override
  String buscaLonga(int limite) {
    return 'O termo passa de $limite caracteres. Encurte o texto para buscar.';
  }

  @override
  String get buscaBuscando => 'Buscando…';

  @override
  String buscaVazia(String termo) {
    return 'Nenhuma mensagem encontrada para “$termo”.';
  }

  @override
  String buscaAchados(int quantidade) {
    String _temp0 = intl.Intl.pluralLogic(
      quantidade,
      locale: localeName,
      other: '$quantidade mensagens encontradas',
      one: '1 mensagem encontrada',
    );
    return '$_temp0';
  }

  @override
  String buscaLocal(String canal, String constelacao) {
    return '# $canal · $constelacao';
  }

  @override
  String buscaQuando(String dia, String hora) {
    return '$dia, $hora';
  }

  @override
  String buscaRotuloDoAchado(String autor, String canal, String constelacao, String quando, String trecho) {
    return '$autor, canal $canal da constelação $constelacao, $quando: $trecho';
  }

  @override
  String get conversaFixar => 'Fixar mensagem';

  @override
  String get conversaDesafixar => 'Desafixar mensagem';

  @override
  String get conversaFixada => 'fixada';

  @override
  String get conversaErroFixarSemPermissao => 'Você não tem permissão para fixar esta mensagem.';

  @override
  String get conversaErroDesafixarSemPermissao => 'Você não tem permissão para desafixar esta mensagem.';

  @override
  String get conversaErroFixacaoSessao => 'A sessão terminou. Entre de novo para fixar mensagens.';

  @override
  String get conversaErroFixacaoMuitas => 'Muitas ações seguidas. Aguarde alguns segundos e tente de novo.';

  @override
  String get fixadasTitulo => 'Mensagens fixadas';

  @override
  String get fixadasCarregando => 'Buscando as mensagens fixadas…';

  @override
  String get fixadasVazia => 'Nada fixado neste canal ainda.';

  @override
  String fixadasQuando(String dia, String hora) {
    return '$dia, $hora';
  }

  @override
  String fixadasRotuloDaLinha(String autor, String quando, String trecho) {
    return '$autor, $quando: $trecho';
  }

  @override
  String get seletorAbrir => 'GIF e figurinhas';

  @override
  String get seletorTitulo => 'GIF e figurinhas';

  @override
  String get seletorAbaGif => 'GIF';

  @override
  String get seletorAbaFigurinhas => 'Figurinhas';

  @override
  String get seletorRotuloDoCampo => 'Buscar GIFs';

  @override
  String get seletorCarregando => 'Carregando…';

  @override
  String get seletorGifsSemDestaques => 'Nenhum GIF em destaque agora.';

  @override
  String seletorGifsVazio(String termo) {
    return 'Nenhum GIF encontrado para “$termo”.';
  }

  @override
  String get seletorSemFigurinhas => 'Esta constelação ainda não tem figurinhas.';

  @override
  String get seletorMais => 'Mostrar mais';

  @override
  String get seletorIndisponivel => 'Os GIFs não estão disponíveis neste servidor.';

  @override
  String get emojiAbrir => 'Emojis';

  @override
  String get emojiTitulo => 'Emojis';

  @override
  String get emojiRotuloDoCampo => 'Buscar emoji';

  @override
  String emojiNadaCom(String termo) {
    return 'Nenhum emoji encontrado para “$termo”.';
  }

  @override
  String get emojiCategoriaRecentes => 'Recentes';

  @override
  String get emojiCategoriaRostos => 'Rostos';

  @override
  String get emojiCategoriaPessoas => 'Pessoas';

  @override
  String get emojiCategoriaNatureza => 'Natureza';

  @override
  String get emojiCategoriaComida => 'Comida';

  @override
  String get emojiCategoriaAtividades => 'Atividades';

  @override
  String get emojiCategoriaViagem => 'Viagem';

  @override
  String get emojiCategoriaObjetos => 'Objetos';

  @override
  String get emojiCategoriaSimbolos => 'Símbolos';
}
