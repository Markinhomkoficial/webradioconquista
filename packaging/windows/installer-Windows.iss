; Instalador do Live Call para OBS Studio 33.0 ou superior (Windows x64).
;
; Instala no formato novo de plugins do OBS 33:
;   C:\ProgramData\obs-studio\plugins\live-call\live-call.dll
;   C:\ProgramData\obs-studio\plugins\live-call\data\...
; Esse local vale para todas as instalacoes do OBS da maquina e nao e
; marcado como "Legacy" no Gerenciador de Plugins.

#ifndef MyAppVersion
  #define MyAppVersion "0.0.0-dev"
#endif

#ifndef MySourceDir
  #define MySourceDir "install"
#endif

#ifndef MyOutputDir
  #define MyOutputDir "."
#endif

#ifndef MyOutputBaseFilename
  #define MyOutputBaseFilename "live-call-windows-x64-setup"
#endif

#define MyPluginName "live-call"
#define MyMinObsMajor 33

[Setup]
AppId={{6C1E2B7A-4F3D-4E8B-9A51-2D7C0F4B8E13}
AppName=Live Call para OBS Studio
AppVersion={#MyAppVersion}
AppVerName=Live Call {#MyAppVersion}
AppPublisher=Live Call
AppPublisherURL=https://github.com/Markinhomkoficial/webradioconquista/tree/live-call
DefaultDirName={commonappdata}\obs-studio\plugins\{#MyPluginName}
DisableDirPage=yes
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
SetupIconFile=live-call.ico
WizardImageFile=wizard-164.bmp,wizard-328.bmp
WizardSmallImageFile=small-55.bmp,small-110.bmp
WizardImageStretch=no
UninstallDisplayIcon={app}\live-call.ico
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyOutputBaseFilename}
UninstallDisplayName=Live Call para OBS Studio
UninstallFilesDir={app}\_uninstall
CloseApplications=yes
CloseApplicationsFilter=obs64.exe
RestartApplications=no

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
Source: "{#MySourceDir}\{#MyPluginName}\{#MyPluginName}.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MySourceDir}\{#MyPluginName}\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "live-call.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MySourceDir}\LICENSE"; DestDir: "{app}\docs"; Flags: ignoreversion
Source: "{#MySourceDir}\README.md"; DestDir: "{app}\docs"; Flags: ignoreversion
Source: "{#MySourceDir}\THIRD_PARTY_LICENSES.md"; DestDir: "{app}\docs"; Flags: ignoreversion

[InstallDelete]
; Remove a copia das versoes 0.1.0 e anteriores, que ficava no layout legado (bin\64bit)
Type: filesandordirs; Name: "{app}\bin"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Run]
Filename: "{code:GetObsExe}"; WorkingDir: "{code:GetObsBinDir}"; Description: "Abrir o OBS Studio agora"; Flags: nowait postinstall skipifsilent unchecked; Check: ObsExeExists

[Code]
var
  ObsRoot: string;

function IsObsInstallDir(const Dir: string): Boolean;
begin
  Result := (Dir <> '') and FileExists(AddBackslash(Dir) + 'bin\64bit\obs64.exe');
end;

function FindObsRoot(): string;
var
  Dir: string;
begin
  Result := '';
  if RegQueryStringValue(HKLM64, 'SOFTWARE\OBS Studio', '', Dir) and IsObsInstallDir(Dir) then begin
    Result := Dir;
    exit;
  end;
  if RegQueryStringValue(HKLM64, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OBS Studio',
    'InstallLocation', Dir) and IsObsInstallDir(Dir) then begin
    Result := Dir;
    exit;
  end;
  Dir := ExpandConstant('{commonpf64}\obs-studio');
  if IsObsInstallDir(Dir) then
    Result := Dir;
end;

function GetObsMajorVersion(const Root: string): Integer;
var
  MS, LS: Cardinal;
begin
  Result := 0;
  if GetVersionNumbers(AddBackslash(Root) + 'bin\64bit\obs64.exe', MS, LS) then
    Result := MS shr 16;
end;

function GetObsExe(Param: string): string;
begin
  Result := AddBackslash(ObsRoot) + 'bin\64bit\obs64.exe';
end;

function GetObsBinDir(Param: string): string;
begin
  Result := AddBackslash(ObsRoot) + 'bin\64bit';
end;

function ObsExeExists(): Boolean;
begin
  Result := IsObsInstallDir(ObsRoot);
end;

function InitializeSetup(): Boolean;
var
  Major: Integer;
begin
  Result := True;
  ObsRoot := FindObsRoot();
  if ObsRoot = '' then begin
    Result := SuppressibleMsgBox('O OBS Studio nao foi encontrado neste computador.' + #13#10#13#10 +
      'O Live Call precisa do OBS Studio {#MyMinObsMajor}.0 ou superior. ' +
      'Deseja instalar o plugin mesmo assim?', mbConfirmation, MB_YESNO, IDYES) = IDYES;
    exit;
  end;

  Major := GetObsMajorVersion(ObsRoot);
  if (Major > 0) and (Major < {#MyMinObsMajor}) then
    Result := SuppressibleMsgBox('A versao do OBS Studio instalada (' + IntToStr(Major) + '.x) e anterior a {#MyMinObsMajor}.0.' + #13#10#13#10 +
      'O Live Call foi feito para o OBS Studio {#MyMinObsMajor}.0 ou superior e pode nao carregar nesta versao. ' +
      'Atualize o OBS em Ajuda > Verificar atualizacoes.' + #13#10#13#10 +
      'Deseja continuar mesmo assim?', mbConfirmation, MB_YESNO, IDYES) = IDYES;
end;
