function statusMsg = bringWindowToFrontPS(windowTitle)
% Probeer 'n spesifieke venster na vore bring en fokus gee mbv sy titel.
% Gebruik PowerShell + WinAPI (FindWindow, ShowWindow, SetForegroundWindow).
% Werk slegs op Windows.
%
% INSETTE:
%   windowTitle - String: Die presiese titel van die venster wat geaktiveer moet word.
%
% UITSETTE:
%   statusMsg   - String: Boodskap wat sukses of die fout aandui.
%
% VOORBEELD:
%   % Kry eers titel van die venster wat jy wil aktiveer:
%   % >> [aktieweTitel, ~] = getActiveWindowTitleWin_v7(); % Gebruik die nuutste weergawe
%   % >> disp(aktieweTitel);
%   % Roep dan met daardie titel:
%   % >> msg = bringWindowToFrontPS(aktieweTitel);
%   % >> disp(msg);
%   % Gee 'n kort pouse voor jy sleutels stuur:
%   % >> pause(0.5);
%   % >> msg_keys = sendAltVPS(); % Gebruik nuutste weergawe

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Valideer Insette ---
    if nargin < 1 || isempty(windowTitle) || (~ischar(windowTitle) && ~isstring(windowTitle))
         error('windowTitle moet ''n geldige, nie-leë string wees.');
    end
    windowTitle = char(windowTitle);

    % --- Genereer tydelike lêerpad ---
    ps1FilePath = [tempname, '.ps1'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath)); % Herroep met finale pad

    % --- Definieer PowerShell Skrip (met param blok) ---
    psScriptLines = {
        % Parameter blok
        'param([Parameter(Mandatory=$true)][string]$windowTitle);'

        % Onderdruk ander strome
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'

        % Definieer WinAPI funksies
        '$csCode = @"'
        'using System;'
        'using System.Runtime.InteropServices;'
        'public class Win32 {'
        '    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);'
        '    [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool SetForegroundWindow(IntPtr hWnd);'
        '    [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);'
        '    [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool IsIconic(IntPtr hWnd);' % Om te kyk of geminimeer
        '    public const int SW_RESTORE = 9;' % Konstante vir ShowWindow
        '}'
        '"@;'
        'Add-Type -TypeDefinition $csCode;' % Geen SilentlyContinue
        '$Error.Clear();'
        '$output = "ErrorPS: Initial state.";'
        '$hwnd = [IntPtr]::Zero;' % Initialiseer hwnd

        'try {'
        '    $hwnd = [Win32]::FindWindow([NullString]::Value, $windowTitle);'
        '    if ($hwnd -ne [IntPtr]::Zero) {'
        '        # Herstel venster as dit geminimeer (iconic) is'
        '        if ([Win32]::IsIconic($hwnd)) {'
        '            [Win32]::ShowWindow($hwnd, [Win32]::SW_RESTORE) | Out-Null;'
        '            Start-Sleep -Milliseconds 100;' % Gee tyd om te herstel
        '        }'
        '        # Bring na vore'
        '        $success = [Win32]::SetForegroundWindow($hwnd);'
        '        if ($success) {'
        '            $output = "SuccessPS: SetForegroundWindow called for [$($windowTitle)].";'
        '        } else {'
        '            # Kry laaste fout as SetForegroundWindow misluk'
        '            $lastError = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error();'
        '            $output = "ErrorPS: SetForegroundWindow failed for [$($windowTitle)]. Win32 Error Code: $lastError. (Check privileges/window state.)";'
        '        }'
        '    } else {'
        '        $output = "ErrorPS: Window not found with title [$($windowTitle)].";'
        '    }'
        '} catch {'
        '    $output = "ErrorPS: Exception during API calls for [$($windowTitle)]: $($_.Exception.Message)";'
        '}'

        'if ($Error.Count -gt 0 -and ($output -eq $null -or $output -notlike "ErrorPS:*")) {'
        '   $output = "ErrorPS: PowerShell Error: $($Error[0].ToString())";' % Vang Add-Type of ander foute
        '}'
        'Write-Output $output;' % Skryf finale status
        };

    % --- Skryf PS1 lêer ---
    fullPsScript = strjoin(psScriptLines, sprintf('\n'));
    fid = fopen(ps1FilePath, 'w', 'n', 'UTF-8');
    if fid == -1; error('Kon nie tydelike PowerShell skrip lêer skep nie: %s', ps1FilePath); end
    fprintf(fid, '%s', fullPsScript);
    fclose(fid);

    % --- Bou en voer system bevel uit met -File ---
    quotedPs1Path = ['"', ps1FilePath, '"'];
    % Haal die venstertitel aan vir die command line argument
    % Ontsnap interne dubbel quotes met backtick ` (al is dit onwaarskynlik in titel)
    escapedTitleArg = strrep(windowTitle, '"', '`"');
    quotedTitleArg = ['"', escapedTitleArg, '"'];

    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s -windowTitle %s', ...
                      quotedPs1Path, quotedTitleArg);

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
    statusMsg = trimmed_cmdout; % Rapporteer spesifieke PS fout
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