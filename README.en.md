# Lsp4Lazarus

[Português](README.md) | **English**

Shows compiler errors in the Lazarus editor **while you type**, without having to
compile. The wrong token gets underlined and the message appears at the end of the same
line:

![Errors appear and go away while the code is typed](docs/images/demo.gif)

The message is only painted: it never becomes part of your code. Once the error is
fixed, it goes away by itself.

## How it works

There are two parts:

- **The `Lsp4Lazarus` package**, installed in the IDE. It sends the text of the editor
  and paints the errors that come back.
- **The `pasls` server**, a separate program that talks to the IDE through the Language
  Server Protocol (LSP). It runs `fpc` itself, with the options of your project, so the
  messages are the same ones you get when compiling.

The server is a fork of
[pascal-language-server](https://github.com/genericptr/pascal-language-server), with the
`compilerCheck` option added in the `fpc-diagnostics` branch.

Checks write everything to a temporary folder. Nothing is written to the project folders.

## Installation

Tested on Windows 11 with Lazarus 4.8 and FPC 3.2.2.

### 1. Build the server

In the folder of this package, clone the `fpc-diagnostics` branch of the fork:

```
git clone -b fpc-diagnostics https://github.com/Rtrevisan20/pascal-language-server.git
```

Then, in Lazarus:

1. Open these packages, without installing them, so that the IDE knows where they are:
   - `C:\lazarus\components\jcf2\jcfbase.lpk`
   - `pascal-language-server\src\protocol\lspprotocol.lpk`
   - `pascal-language-server\src\serverprotocol\lspserver.lpk`
2. Use **Project > Open Project** to open
   `pascal-language-server\src\standard\pasls.lpi`.
3. Use **Run > Build**. The result is `pasls.exe`, in the same folder as the project.

It's a console program: it doesn't open any window.

### 2. Install the package

1. Open `Lsp4Lazarus.lpk`.
2. Click **Use > Install** and confirm rebuilding the IDE.

## Usage

Open a project that is saved to disk and type. The check runs after a short pause.

| What | Where |
|---|---|
| Full message | Hold the mouse over the error |
| List of errors of the open files | **View > Code errors (Lsp4Lazarus)**; double-click to jump to the line |
| Restart the server | **Tools > Lsp4Lazarus: restart server** |
| Options | **Tools > Options > Environment > Lsp4Lazarus** |

Options:

| Option | Default |
|---|---|
| Show errors while typing | On |
| Show the message at the end of the line | On |
| Show: only errors, errors and warnings, or everything | Errors and warnings |
| Pause in typing before checking | 500 ms |
| Path of the server | Empty: the `pasls` in the folder of the package |

## Limits

- New files are checked only after they are saved for the first time.
- Include files (`.inc`) are not checked on their own, only through the units that use
  them.
- The sources of Lazarus and FPC are not checked.
- If the packages used by the project were never compiled, "Can't find unit" may appear.
  Compile the project once.
- The compiler messages are always in English.

## Troubleshooting

- **Nothing shows up:** open the list of errors. The status of the server is at the
  bottom.
- **"pasls server not found":** build `pasls` or set its path
  in the options.
- **An error that compiling doesn't report:** check that the file belongs to the project
  or to a package that is open or installed. That's where the compiler options come from.

## Structure

```
Lsp4Lazarus.lpk
src/
  Model/        diagnostics, protocol, server process, settings
  View/         painting in the editor, hint, list of errors, options
  Controller/   IDE events and project options
languages/      translations
tests/          unit tests and a visual test of the painting
```

The tests are in `tests/Lsp4LazarusTests.lpi`. The ones that use the server need the
environment variables `LSP_TEST_SERVER` (path of `pasls`) and `PP` (path of `fpc`);
without them, they are skipped.

## Translations

The package follows the language of the IDE: Portuguese (Brazil) or, for any other
language, English. To add one, copy `languages/Lsp4Lazarus.Model.Strings.pot` to
`Lsp4Lazarus.Model.Strings.<language>.po`, for example `.de.po`, and translate it. Pull
requests are welcome.

## Made with the help of AI

This plugin was developed with the help of
[Claude Code](https://claude.com/claude-code), by Anthropic, using the
**Claude Opus 5.6** model.

## License

Lsp4Lazarus is released under the [MIT](LICENSE) license. The `pasls` server is a separate
program with its own license (GPL-3.0).
