function statusMsg = sendKeyVKPS(vkCode, delayMs)
% DIAGNOSTIESE TOETS: Stuur 'n ENKELE Virtual Key kode (af en op)
% na die aktiewe venster via PowerShell + SendInput + Temp lêer.
% Weergawe VK_Test_v1
% WAARSKUWING: Stuur na die venster wat TANS FOKUS het!
%
% INSETTE:
%   vkCode     - Numeries: Die Virtual-Key kode om te stuur (bv. 0x41 vir 'A').
%   delayMs    - Opsioneel: Pouse in ms na die aksie. Verstek=50.
%
% UITSETTE:
%   statusMsg  - String: Boodskap wat sukses of fout aandui.
%
% VOORBEELD:
%   % Maak Notepad oop, klik daarin, roep dan vanuit MATLAB:
%   VK_A = 0x41; % Hex kode vir 'A' sleutel
%   msg = sendKeyVKPS(VK_A);
%   disp(msg); % Kyk of 'a' in Notepad verskyn (of 'A' as CapsLock aan is)

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Valideer Insette ---
    if nargin < 1 || ~isnumeric(vkCode) || ~isscalar(vkCode) || ~isfinite(vkCode)
        error('vkCode moet ''n geldige numeriese skaleer wees (bv. 0x41 vir A).');
    end
    vkCode = floor(vkCode); % Maak seker dis heelgetal

    if nargin < 2 || isempty(delayMs); delayMs = 50; else; delayMs = floor(max(0, delayMs)); end

    % --- Genereer tydelike lêerpad ---
    ps1FilePath = [tempname, '.ps1'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath)); % Herroep met finale pad

    % --- Definieer PowerShell Skrip ---
    psScriptLines = {
        % Parameter blok
        'param('
        '    [Parameter(Mandatory=$true)][int]$vkCode,'
        '    [Parameter(Mandatory=$true)][int]$delayMs'
        ');'
        % Onderdruk ander strome
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'
        % C# Definisies (dieselfde as voorheen)
        '$csCode = @"'
        'using System; using System.Runtime.InteropServices;'
        'public class Win32 {'
        '    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint Type; public InputUnion U; }'
        '    [StructLayout(LayoutKind.Explicit)] public struct InputUnion { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; [FieldOffset(0)] public HARDWAREINPUT hi; }'
        '    [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }'
        '    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }'
        '    [StructLayout(LayoutKind.Sequential)] public struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }'
        '    [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);'
        '    public const uint INPUT_KEYBOARD = 1;'
        '    public const uint KEYEVENTF_KEYUP = 0x0002;' % Key Up flag
        '}'
        '"@;'
        'Add-Type -TypeDefinition $csCode;' % Geen SilentlyContinue
        '$Error.Clear();'
        '$output = "ErrorPS: Initial state.";'

        'try {'
        '    $inputSize = 40;' % Hardcoded x64
        '    $inputs = New-Object Win32+INPUT[] 2;' % Net KeyDown + KeyUp nodig
        '    # Initialiseer strukture'
        '    $inputs[0] = New-Object Win32+INPUT;'
        '    $inputs[0].Type = [Win32]::INPUT_KEYBOARD;'
        '    $inputs[0].U = New-Object Win32+InputUnion;'
        '    $inputs[0].U.ki = New-Object Win32+KEYBDINPUT;'
        '    $inputs[0].U.ki.wScan = 0; $inputs[0].U.ki.time = 0; $inputs[0].U.ki.dwExtraInfo = [IntPtr]::Zero;'
        '    $inputs[1] = New-Object Win32+INPUT;'
        '    $inputs[1].Type = [Win32]::INPUT_KEYBOARD;'
        '    $inputs[1].U = New-Object Win32+InputUnion;'
        '    $inputs[1].U.ki = New-Object Win32+KEYBDINPUT;'
        '    $inputs[1].U.ki.wScan = 0; $inputs[1].U.ki.time = 0; $inputs[1].U.ki.dwExtraInfo = [IntPtr]::Zero;'

        '    # --- Definieer KeyDown + KeyUp Events ---'
        '    $KEYEVENTF_KEYUP = [Win32]::KEYEVENTF_KEYUP;'
        '    # 1. Key Down'
        '    $inputs[0].U.ki.wVk = $vkCode;'
        '    $inputs[0].U.ki.dwFlags = 0;' %  KeyDown
        '    # 2. Key Up'
        '    $inputs[1].U.ki.wVk = $vkCode;'
        '    $inputs[1].U.ki.dwFlags = $KEYEVENTF_KEYUP;' %  KeyUp

        '    # Stuur die 2 events'
        '    $sent = [Win32]::SendInput(2, $inputs, $inputSize);'
        '    if ($sent -ne 2) { throw "SendInput failed for VK code [$($vkCode)]. Expected 2 events, sent $sent."; }'
        '    # Opsionele pouse'
        '    if ($delayMs -gt 0) { Start-Sleep -Milliseconds $delayMs; }'
        '    $output = "SuccessPS: Sent VK code [$($vkCode)].";' %  Sukses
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
    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s -vkCode %d -delayMs %d', ...
                      quotedPs1Path, vkCode, delayMs);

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
elseif contains(cmdout, 'Add-Type') && contains(cmdout, ' : Error')
     statusMsg = sprintf('Fout: Add-Type het misluk. Gaan C# kode na. Uitvoer:\n%s', cmdout);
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
        % try; delete(ps1Path); catch; end
    end
end