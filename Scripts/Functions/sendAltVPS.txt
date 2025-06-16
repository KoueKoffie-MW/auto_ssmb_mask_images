function statusMsg = sendAltVPS(delayMs)
% Stuur die Alt+V sleutelkombinasie na die aktiewe venster deur 'n
% tydelike PS1 lêer en SendInput te gebruik.
% Weergawe 3: Korrigeer C# struktuur definisies.
% WAARSKUWING: Stuur na die venster wat TANS FOKUS het!
%
% INSETTE:
%   delayMs    - Opsioneel: Pouse in ms na die volle kombinasie. Verstek=50.
%
% UITSETTE:
%   statusMsg  - String: Boodskap wat sukses of fout aandui.

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Valideer Insette ---
     if nargin < 1 || isempty(delayMs)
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

    % --- Definieer PowerShell Skrip (met param blok vir delay) ---
    psScriptLines = {
        % Parameter blok
        'param('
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
        '    public const uint KEYEVENTF_KEYUP = 0x0002;' % Key Up flag
        '}' % <<< Klas eindig
        '"@;'
        'Add-Type -TypeDefinition $csCode;'
        '$Error.Clear();'
        '$output = "ErrorPS: Unspecified error during execution.";'

        'try {'
        '    $inputSize = 40;' % Hardcoded grootte vir INPUT struct op x64 Windows
        '    $inputs = New-Object Win32+INPUT[] 4;' %  Array vir 4 events
        '    for ($i = 0; $i -lt 4; $i++) {' %  Initialiseer strukture
        '        $inputs[$i] = New-Object Win32+INPUT;'
        '        $inputs[$i].Type = [Win32]::INPUT_KEYBOARD;'
        '        $inputs[$i].U = New-Object Win32+InputUnion;'
        '        $inputs[$i].U.ki = New-Object Win32+KEYBDINPUT;'
        '        $inputs[$i].U.ki.wScan = 0; $inputs[$i].U.ki.time = 0; $inputs[$i].U.ki.dwExtraInfo = [IntPtr]::Zero;'
        '    }'
        '    # --- Definieer Alt+V Sekwensie ---'
        '    $VK_MENU = 0x12; $VK_V = 0x56; $KEYEVENTF_KEYUP = [Win32]::KEYEVENTF_KEYUP;'
        '    $inputs[0].U.ki.wVk = $VK_MENU; $inputs[0].U.ki.dwFlags = 0;'          %  Alt Down
        '    $inputs[1].U.ki.wVk = $VK_V;    $inputs[1].U.ki.dwFlags = 0;'          %  V Down
        '    $inputs[2].U.ki.wVk = $VK_V;    $inputs[2].U.ki.dwFlags = $KEYEVENTF_KEYUP;' %  V Up
        '    $inputs[3].U.ki.wVk = $VK_MENU; $inputs[3].U.ki.dwFlags = $KEYEVENTF_KEYUP;' %  Alt Up
        '    # Stuur events'
        '    $sent = [Win32]::SendInput(4, $inputs, $inputSize);'
        '    if ($sent -ne 4) { throw "SendInput failed for Alt+V."; }'
        '    if ($delayMs -gt 0) { Start-Sleep -Milliseconds $delayMs; }'
        '    $output = "SuccessPS: Sent Alt+V sequence.";'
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
    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s -delayMs %d', ...
                      quotedPs1Path, delayMs);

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