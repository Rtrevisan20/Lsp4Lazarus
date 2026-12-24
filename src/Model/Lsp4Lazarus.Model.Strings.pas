unit Lsp4Lazarus.Model.Strings;

{ Textos que o usuário vê. Ficam em inglês aqui; as traduções estão em "languages" e
  a IDE as carrega conforme o idioma dela. }

{$mode objfpc}{$H+}

interface

resourcestring
  { Menus }
  rsMenuList = 'Code errors (Lsp4Lazarus)';
  rsMenuRestart = 'Lsp4Lazarus: restart server';

  { Situação do servidor }
  rsStarting = 'Starting the server...';
  rsReady = 'Server running';
  rsDisabled = 'Turned off in the options';
  rsNotFound = 'pasls server not found: "%s". Build pasls or set its path in Tools > '
    + 'Options > Environment > Lsp4Lazarus.';
  rsCannotStart = 'Could not start the server: %s';
  rsCrashed = 'The server stopped %d times in a row and was turned off. Use Tools > '
    + 'Lsp4Lazarus: restart server.';

  { Lista de erros }
  rsKind = 'Kind';
  rsFile = 'File';
  rsLine = 'Line';
  rsMessage = 'Message';
  rsError = 'Error';
  rsWarning = 'Warning';
  rsNote = 'Note';
  rsHint = 'Hint';

  { Opções }
  rsEnabled = 'Show errors while typing';
  rsMessages = 'Show the message at the end of the line';
  rsLevel = 'Show:';
  rsLevelErrors = 'Only errors';
  rsLevelWarnings = 'Errors and warnings';
  rsLevelAll = 'Everything, including notes and hints';
  rsDelay = 'Pause in typing before checking (milliseconds):';
  rsServer = 'Path of the server (pasls):';
  rsServerHint = 'Empty: uses the pasls in the folder of the package.';

implementation

end.
