function statusMsg = sendKeystrokesPS(textToType, delayMs)
% Stuur toetsaanslae na die aktiewe venster deur 'n tydelike PS1 lêer
% en SendInput te gebruik.
% Weergawe 3: Korrigeer C# struktuur definisies en laat leë string toe.
% WAARSKUWING: Stuur na die venster wat TANS FOKUS het!
%
% INSETTE:
%   textToType - String: Die teks wat getik moet word. Kan leeg wees.
%   delayMs    - Opsioneel: Pouse in ms na elke karakter. Verstek=50.
%
% UITSETTE:
%   statusMsg  - String: Boodskap wat sukses of fout aandui.

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Valideer Insette ---
    if nargin < 1 || (~ischar(textToType) && ~isstring(textToType))
        % Laat leë char '' toe, maar nie bv. [] nie.
         if ~isequal(textToType, '')
            error('textToType moet ''n string of karaktervektor wees.');
         end
    end
    textToType = char(textToType); % Maak seker dis char array

    if nargin < 2 || isempty(delayMs)
        delayMs = 50;
    else
        if ~isnumeric(delayMs) || ~isscalar(delayMs) || delayMs < 0
            warning('Ongeldige delayMs, gebruik verstek 50ms.');
            delayMs = 50;
        else
            delayMs = floor(delayMs);
        end
    end

    % --- Genereer tydelike lêerpad ---
    ps1FilePath = [tempname, '.ps1'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

    % --- Definieer PowerShell Skrip ---
    psScriptLines = {
        % Parameter blok - laat leë string toe vir textToType
        'param('
        '    [Parameter(Mandatory=$true)][AllowEmptyString()][string]$textToType,' % <<< [AllowEmptyString()] bygevoeg
        '    [Parameter(Mandatory=$true)][int]$delayMs'
        ');'

        % Onderdruk ander strome
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'

        % Definieer WinAPI SendInput (met korrekte C# strukture BINNE die klas)
        '$csCode = @"'
        'using System;'
        'using System.Runtime.InteropServices;'
        'public class Win32 {' % <<< Klas begin
        '    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint Type; public InputUnion U; }' % <<< Binne klas
        '    [StructLayout(LayoutKind.Explicit)] public struct InputUnion { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; [FieldOffset(0)] public HARDWAREINPUT hi; }' % <<< Binne klas
        '    [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }' % <<< Binne klas
        '    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }' % <<< Binne klas
        '    [StructLayout(LayoutKind.Sequential)] public struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }' % <<< Binne klas

        '    [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);'
        '    public const uint INPUT_KEYBOARD = 1;'
        '    public const uint KEYEVENTF_UNICODE = 0x0004;'
        '    public const uint KEYEVENTF_KEYUP = 0x0002;'
        '}' % <<< Klas eindig
        '"@;'
        'Add-Type -TypeDefinition $csCode;'
        '$Error.Clear();'
        '$output = "ErrorPS: Unspecified error during execution.";'

        'try {'
        '    $inputSize = 40;' % Hardcoded grootte vir INPUT struct op x64 Windows
        '    $inputs = New-Object Win32+INPUT[] 2; # Gebruik nou Win32+INPUT'
        '    $inputs[0].Type = [Win32]::INPUT_KEYBOARD; $inputs[0].U = New-Object Win32+InputUnion; $inputs[0].U.ki = New-Object Win32+KEYBDINPUT;'
        '    $inputs[1].Type = [Win32]::INPUT_KEYBOARD; $inputs[1].U = New-Object Win32+InputUnion; $inputs[1].U.ki = New-Object Win32+KEYBDINPUT;'
        '    $dwExtraInfo = [IntPtr]::Zero;'

        '    foreach ($char in $textToType.ToCharArray()) {'
        '        $inputs[0].U.ki.wVk = 0; $inputs[0].U.ki.wScan = [System.Convert]::ToUInt16($char); $inputs[0].U.ki.dwFlags = [Win32]::KEYEVENTF_UNICODE; $inputs[0].U.ki.time = 0; $inputs[0].U.ki.dwExtraInfo = $dwExtraInfo;'
        '        $inputs[1].U.ki.wVk = 0; $inputs[1].U.ki.wScan = [System.Convert]::ToUInt16($char); $inputs[1].U.ki.dwFlags = [Win32]::KEYEVENTF_UNICODE + [Win32]::KEYEVENTF_KEYUP; $inputs[1].U.ki.time = 0; $inputs[1].U.ki.dwExtraInfo = $dwExtraInfo;'
        '        $sent = [Win32]::SendInput(2, $inputs, $inputSize);'
        '        if ($sent -ne 2) { throw "SendInput failed for char code [$([System.Convert]::ToUInt16($char))]."; }'
        '        if ($delayMs -gt 0) { Start-Sleep -Milliseconds $delayMs; }'
        '    }'
        '    $output = "SuccessPS: Keystrokes sent.";'
        '} catch {'
        '    $output = "ErrorPS: $($_.Exception.Message)";'
        '}'
        'if ($Error.Count -gt 0 -and ($output -eq $null -or $output -notlike "ErrorPS:*")) {'
        '   $output = "ErrorPS: PowerShell Error: $($Error[0].ToString())";'
        '}'
        'Write-Output $output;'
        };

     % --- Skryf PS1 lêer ---
    fullPsScript = strjoin(psScriptLines, sprintf('\n'));
    fid = fopen(ps1FilePath, 'w', 'n', 'UTF-8');
    if fid == -1; error('Kon nie tydelike PowerShell skrip lêer skep nie: %s', ps1FilePath); end
    fprintf(fid, '%s', fullPsScript);
    fclose(fid);

    % --- Bou en voer system bevel uit met -File ---
    quotedPs1Path = ['"', ps1FilePath, '"'];
    % Haal teks aan vir argument - ontsnap interne dubbel quotes met backtick `
    escapedTextArg = strrep(textToType, '"', '`"');
    quotedTextArg = ['"', escapedTextArg, '"'];

    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s -textToType %s -delayMs %d', ...
                      quotedPs1Path, quotedTextArg, delayMs);

catch ME_setup
    statusMsg = sprintf('Fout tydens opstel/skryf van PS1 lêer: %s', ME_setup.message);
    warning(statusMsg);
    return;
end

% --- Voer PowerShell uit ---
try
    [status, cmdout] = system(command);
catch ME_system
    statusMsg = sprintf('Fout tydens system(): %s', ME_system.message);
    warning(statusMsg);
    return;
end

% --- Verwerk Resultate ---
trimmed_cmdout = strtrim(cmdout);
if status == 0 && contains(trimmed_cmdout, 'SuccessPS')
    statusMsg = trimmed_cmdout;
elseif status == 0 && startsWith(trimmed_cmdout, 'ErrorPS:')
    statusMsg = trimmed_cmdout;
else
    statusMsg = sprintf('Fout: PS bevel misluk (Status %d) of onverwagte uitvoer. Uitvoer:\n%s', status, cmdout);
end

% Vee lêer uit
cleanupTempFiles(ps1FilePath);

end % Einde van hoof funksie

% --- Hulpfunksie vir Skoonmaak ---
function cleanupTempFiles(ps1Path)
    if ~isempty(ps1Path) && exist(ps1Path, 'file') == 2
        try; delete(ps1Path); catch; end
    end
end