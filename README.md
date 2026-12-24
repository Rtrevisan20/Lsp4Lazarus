# Lsp4Lazarus

**Português** | [English](README.en.md)

Mostra os erros do compilador no editor do Lazarus **enquanto você digita**, sem
precisar compilar. O trecho errado fica sublinhado e a mensagem aparece no fim da
própria linha:

![Os erros aparecem e somem enquanto o código é digitado](docs/images/demo.gif)

A mensagem é só desenhada: nunca entra no seu código. Quando o erro é corrigido, ela
some sozinha.

## Como funciona

São duas peças:

- **O pacote `Lsp4Lazarus`**, instalado na IDE. Envia o texto do editor e desenha os
  erros que voltam.
- **O servidor `pasls`**, um programa à parte, que conversa com a IDE pelo protocolo
  LSP. Ele executa o próprio `fpc`, com as mesmas opções do seu projeto, então as
  mensagens são as mesmas da compilação.

O servidor é um fork do
[pascal-language-server](https://github.com/genericptr/pascal-language-server), com a
opção `compilerCheck` acrescentada na branch `fpc-diagnostics`.

A verificação grava tudo em uma pasta temporária. Nada é escrito nas pastas do projeto.

## Instalação

Testado no Windows 11 com Lazarus 4.8 e FPC 3.2.2.

### 1. Compilar o servidor

Na pasta deste pacote, baixe o fork na branch `fpc-diagnostics`:

```
git clone -b fpc-diagnostics https://github.com/Rtrevisan20/pascal-language-server.git
```

Depois, no Lazarus:

1. Abra, sem instalar, estes pacotes, para a IDE saber onde estão:
   - `C:\lazarus\components\jcf2\jcfbase.lpk`
   - `pascal-language-server\src\protocol\lspprotocol.lpk`
   - `pascal-language-server\src\serverprotocol\lspserver.lpk`
2. Em **Projeto > Abrir projeto**, abra `pascal-language-server\src\standard\pasls.lpi`.
3. Use **Executar > Construir**. O resultado é `pasls.exe`, na mesma pasta do projeto.

É um programa de console: não abre nenhuma janela.

### 2. Instalar o pacote

1. Abra `Lsp4Lazarus.lpk`.
2. Clique em **Usar > Instalar** e confirme a reconstrução da IDE.

## Uso

Abra um projeto salvo em disco e digite. A verificação acontece depois de uma pequena
pausa.

| O quê | Onde |
|---|---|
| Mensagem completa | Pare o mouse sobre o erro |
| Lista de erros dos arquivos abertos | **Exibir > Erros do código (Lsp4Lazarus)**; duplo clique vai até a linha |
| Reiniciar o servidor | **Ferramentas > Lsp4Lazarus: reiniciar servidor** |
| Opções | **Ferramentas > Opções > Ambiente > Lsp4Lazarus** |

Opções:

| Opção | Padrão |
|---|---|
| Mostrar os erros enquanto digito | Ligado |
| Mostrar a mensagem no fim da linha | Ligado |
| Mostrar: só erros, erros e avisos, ou tudo | Erros e avisos |
| Pausa sem digitar antes de verificar | 500 ms |
| Caminho do servidor | Em branco: o `pasls` da pasta do pacote |

## Limites

- Arquivos novos só são verificados depois de salvos pela primeira vez.
- Includes (`.inc`) não são verificados sozinhos, só pela unit que os usa.
- Os fontes do Lazarus e do FPC não são verificados.
- Se os pacotes que o projeto usa nunca foram compilados, pode aparecer "Can't find
  unit". Compile o projeto uma vez.
- As mensagens do compilador aparecem sempre em inglês.

## Problemas

- **Nada aparece:** abra a lista de erros. O rodapé mostra a situação do servidor.
- **"Servidor pasls não encontrado":** compile o `pasls` ou informe o caminho nas opções.
- **Um erro que a compilação não acusa:** confira se o arquivo faz parte do projeto ou
  de um pacote aberto ou instalado. É de lá que vêm as opções de compilação.

## Estrutura

```
Lsp4Lazarus.lpk
src/
  Model/        diagnósticos, protocolo, processo do servidor, configurações
  View/         desenho no editor, dica, lista de erros, opções
  Controller/   eventos da IDE e opções do projeto
languages/      traduções
tests/          testes de unidade e teste visual do desenho
```

Os testes ficam em `tests/Lsp4LazarusTests.lpi`. Os que usam o servidor precisam das
variáveis de ambiente `LSP_TEST_SERVER` (caminho do `pasls`) e `PP` (caminho do `fpc`);
sem elas, são ignorados.

## Traduções

O pacote segue o idioma da IDE: português do Brasil ou, nos outros idiomas, inglês. Para
acrescentar um, copie `languages/Lsp4Lazarus.Model.Strings.pot` para
`Lsp4Lazarus.Model.Strings.<idioma>.po`, por exemplo `.es.po`, e traduza.

## Feito com a ajuda de IA

Este plugin foi desenvolvido com a ajuda do
[Claude Code](https://claude.com/claude-code), da Anthropic, usando o modelo
**Claude Opus 5.6**.

## Licença

O Lsp4Lazarus usa a licença [MIT](LICENSE). O servidor `pasls` é um programa separado,
com licença própria (GPL-3.0).
