# LSP para a IDE do Lazarus: desenho da primeira versão

Data: 24/12/2026. Situação: aguardando aprovação.

## Por que

No Delphi, o Code Insight confere o código enquanto se digita e sublinha o erro em vermelho. No Lazarus, isso só acontece ao compilar. Depois de corrigido, o sublinhado continua até a próxima compilação.

## Objetivos

1. O erro aparece sublinhado enquanto se digita, sem salvar nem compilar.
2. O sublinhado some sozinho quando o erro é corrigido, inclusive o deixado por uma compilação normal.
3. Os erros são os do compilador real (tipos, identificadores), não só os de sintaxe.
4. A IDE nunca trava por causa da verificação.

## Fora da primeira versão

- Trocar o completion, a navegação ou o rename da IDE. Eles já usam o CodeTools, o mesmo motor do `pasls`.
- VS Code e outros editores. O servidor continua compatível com eles, mas não é o foco.
- Verificar o projeto inteiro. Só a unit ativa é verificada.

**Seria um fracasso se:** mostrasse erros falsos, deixasse a digitação lenta ou alterasse arquivos do projeto.

## Como o usuário vê

    procedure TForm1.Button1Click(Sender: TObject);
    var i: Integer;
    begin
      i := 'abc';   Incompatible types: got "Constant String" expected "LongInt"
           ~~~~~
    end;

O `~~~~~` representa o sublinhado vermelho, que fica na própria linha. Nenhuma linha é criada.

- Ele para de digitar e, logo depois, o trecho fica sublinhado em vermelho.
- A mensagem do compilador aparece **no fim da mesma linha**, depois do código, em cor discreta.
- A mensagem é só desenhada na tela: não entra no arquivo, não é salva, não pode ser selecionada nem copiada, e o cursor passa como se ela não existisse.
- Se a mensagem não couber, é cortada com "..." e o texto completo aparece com o mouse em cima.
- Com mais de um erro na linha, aparece o primeiro e a quantidade restante, como "(+2)".
- Ao editar a linha, a mensagem some e só volta se a próxima verificação ainda achar erro.
- Uma janela lista os erros da unit; dois cliques levam à linha.
- Ao corrigir, o sublinhado some na verificação seguinte.
- Há uma opção para ligar e desligar.

## Abordagens consideradas

| Abordagem | A favor | Contra |
|---|---|---|
| **A. Pacote na IDE + `pasls` melhorado (escolhida)** | Mesma divisão do Delphi (`IDELSP290.bpl` + `DelphiLSP.exe`); travamentos ficam fora da IDE; serve a outros editores | Duas peças para manter |
| B. Só um pacote que chama o `fpc` | Mais rápido de fazer | Não é um LSP; não serve fora da IDE |
| C. Servidor novo, do zero | Controle total | Refaz o que o `pasls` já tem |

O usuário aprovou a A em 24/12/2026.

## Peças

    IDE do Lazarus
      pacote (cliente LSP) --JSON-RPC via stdin/stdout--> pasls.exe --> fpc.exe
      sublinha e lista    <------ publishDiagnostics ----

**1. Pacote da IDE** (Lazarus/FPC)
- Inicia o `pasls` e o reinicia se ele cair. A leitura fica em uma thread, para não travar a IDE.
- Envia o texto do editor, mesmo não salvo, após uma pausa na digitação.
- Envia as opções de compilação do projeto ativo. Quem resolve macros e pacotes é a IDE.
- Desenha os sublinhados e a mensagem no fim da linha, alimenta a lista e remove as marcas antigas da compilação.
- Descarta respostas de uma versão antiga do texto.

**2. Servidor `pasls`** (fork do genericptr, GPL-3.0)
- Correção do Access violation quando o cliente não envia `clientInfo` (`PasLS.General.pas:258`).
- Novo verificador, que executa o `fpc` e converte as mensagens em diagnósticos LSP.
- Só uma verificação por vez. Se o texto mudar, a atual é cancelada.

**3. Como o verificador trabalha**
- Grava os editores modificados em uma pasta temporária, que vem primeiro nos caminhos de busca.
- Compila só a unit ativa, sem linkar, com toda a saída na pasta temporária.
- Nunca grava nas pastas do projeto.

## Medições (FPC 3.2.2, na máquina do usuário)

| Caso | Tempo |
|---|---|
| Unit de 6.313 linhas | cerca de 0,25 s |
| `sourceeditor.pp` da IDE, 12.177 linhas e centenas de dependências | 1,2 a 1,9 s |

São tempos com as dependências já compiladas. Falta medir um projeto que nunca foi compilado.

## Riscos

- **Erros falsos de arquivos auxiliares.** Aconteceu no teste: compilada fora da pasta original, a unit acusou a falta de `bookmark.res`. O verificador precisa resolver `.res`, `.lfm` e `.inc` pela pasta original e ter testes para isso.
- **Erro de sintaxe esconde os seguintes.** O `fpc` pode parar no primeiro; os demais surgem após a correção.
- **Sublinhado no editor.** O gerenciador de marcações do SynEdit parece acessível a pacotes, mas isso ainda não foi testado.
- **Mensagem no fim da linha.** O SynEdit avisa os pacotes depois de pintar o texto (`RegisterPaintEventHandler`, evento `peAfterPaint`) e converte linha e coluna em pixels, o que basta para desenhar por cima. O protótipo precisa provar que não sobram restos ao rolar a tela, digitar ou dobrar código.
- **Projeto oficial.** A Free Pascal Foundation lista um projeto parecido, de 2023. Perguntar no fórum do Lazarus sobre a situação dele.

## Ordem de construção

1. Protótipo do pacote, para provar que dá para sublinhar, escrever a mensagem no fim da linha e limpar os dois.
2. Correção do `clientInfo` e verificador com `fpc`, com testes.
3. Pacote conversando com o servidor.
4. Lista de erros e opções.
5. Teste em um projeto real, com formulários e pacotes.

## Decisões minhas, para conferir

- Só erros ficam visíveis no início; avisos e dicas entram como opção desligada.
- A mensagem no fim da linha pode ser desligada, mantendo só o sublinhado (a ideia de mostrá-la ali foi do usuário).
- Pausa de 500 ms após a digitação, configurável.
- Alvo inicial: Lazarus 4.8 com FPC 3.2.2, no Windows 64 bits.
- O pacote fica em `D:\RecursosGitHub\HDLsp4Lazarus`, separado do clone do `pasls`.
- Licença GPL, por causa do `pasls` e do CodeTools.
