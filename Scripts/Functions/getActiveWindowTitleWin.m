function [vensterTitel, statusMsg] = getActiveWindowTitleWin()
% Probeer die titel van die huidige aktiewe venster op die skerm kry (Windows-spesifiek).
% Weergawe 7: Onderdruk Progress/Information strome in PowerShell.
%
% UITSETTE:
%   vensterTitel - String: Die titel van die venster wat tans fokus het.
%                  Gee '' terug as geen venster fokus het nie of 'n fout opduik.
%   statusMsg    - String: Boodskap wat sukses of die fout aandui.
%
% HOE OM TE GEBRUIK:
%   1. Klik op die venster waarvan jy die titel wil hê om seker te maak dit is aktief.
%   2. Roep hierdie funksie direk daarna vanuit MATLAB:
%      >> [titel, msg] = getActiveWindowTitleWin_v7(); % Let op die _v7
%      >> disp(msg);
%      >> disp(['Aktiewe venster titel: "', titel, '"']);

vensterTitel = '';
statusMsg = 'Onbekende fout.';

% PowerShell skrip - met onderdrukking van Progress/Information strome
psScriptLines = {
    % Stel voorkeure om Progress en Information strome stil te maak
    '$ProgressPreference = ''SilentlyContinue'';'
    '$InformationPreference = ''SilentlyContinue'';'

    % --- Res van die skrip bly dieselfde ---
    '$csCode = @"'  % Gebruik PowerShell Here-String vir C#
    'using System;'
    'using System.Runtime.InteropServices;'
    'using System.Text;'
    'public class Win32 {'
    '    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();'
    '    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern int GetWindowTextLength(IntPtr hWnd);'
    '    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);'
    '}'
    '"@;'  % Einde van Here-String
    'Add-Type -TypeDefinition $csCode -ErrorAction SilentlyContinue;' % Probeer Add-Type foute stil hanteer
    '$Error.Clear();' % Maak vorige foute skoon
    '$output = $null;' % Initialize output variable
    '$hwnd = [Win32]::GetForegroundWindow();'
    'if ($hwnd -ne [IntPtr]::Zero) {'
    '    $length = [Win32]::GetWindowTextLength($hwnd);'
    '    if ($length -gt 0) {'
    '        $sb = New-Object System.Text.StringBuilder ($length + 1);'
    '        $resultLength = [Win32]::GetWindowText($hwnd, $sb, $sb.Capacity);'
    '        if ($resultLength -gt 0) { $output = $sb.ToString(); }' % Assign title
    '        else { $output = "ErrorPS: Could not get window text."; }'
    '    } else { $output = ""; }' % Geen titel
    '} else {'
    '    $output = "ErrorPS: Could not get foreground window handle.";'
    '}'
    'if ($Error.Count -gt 0 -and ($output -eq $null -or $output -notlike "ErrorPS:*")) { ' % As daar 'n fout was EN ons het nie reeds 'n ErrorPS boodskap nie
    '   $output = "ErrorPS: $($Error[0].ToString())"; ' % Rapporteer die eerste PS fout
    '}'
    'Write-Output $output;' % Skryf die finale resultaat na standard output
    }; % <<< Krulhakie

% Verbind lyne met nuwelyn karakter vir die script self
fullPsScript = strjoin(psScriptLines, sprintf('\n'));

try
    % Skakel script om na UTF-16LE bytes (vereis deur -EncodedCommand)
    utf16Bytes = unicode2native(fullPsScript, 'UTF-16LE');

    % Base64 enkodeer die bytes
    base64Script = matlab.net.base64encode(utf16Bytes);

    % Bou die system bevel
    command = sprintf('powershell -NoProfile -EncodedCommand %s', base64Script);

catch ME_encode
     statusMsg = sprintf('Fout tydens enkodering van PowerShell bevel: %s', ME_encode.message);
     vensterTitel = '';
     return; % Stop uitvoering hier
end

% --- Voer uit en verwerk ---
[status, cmdout] = system(command);

if status == 0
    trimmed_cmdout = strtrim(cmdout);
    % Kyk vir ons spesifieke foute wat deur Write-Output geskryf is
    if startsWith(trimmed_cmdout, 'ErrorPS:')
        statusMsg = trimmed_cmdout;
        vensterTitel = '';
     % Kyk of dit steeds CLIXML is (just in case die voorkeur-instelling nie werk nie)
    elseif contains(trimmed_cmdout, '#< CLIXML')
        statusMsg = 'Waarskuwing: Steeds CLIXML ontvang ten spyte van voorkeur-instellings.';
        % Probeer vorige CLIXML parsing logika (opsioneel, kan verwyder word as onnodig)
         titleMatch = regexp(cmdout, '<S N="Message">(.*?)</S>', 'tokens', 'once');
         if ~isempty(titleMatch)
             vensterTitel = strtrim(titleMatch{1});
             statusMsg = [statusMsg, ' Kon titel onttrek.'];
         else
             vensterTitel = ''; % Kon nie onttrek nie
             statusMsg = [statusMsg, ' Kon nie titel onttrek nie.'];
         end
    % Kyk vir ander moontlike PowerShell foute
    elseif contains(trimmed_cmdout, ' : ', 'IgnoreCase', true) && (contains(trimmed_cmdout, 'Exception', 'IgnoreCase', true) || contains(trimmed_cmdout, 'Error', 'IgnoreCase', true))
         statusMsg = sprintf('Fout: PowerShell het ''n fout gerapporteer. Uitvoer:\n%s', cmdout);
         vensterTitel = '';
    else
        % Aanvaar die uitvoer as die skoon titel
        vensterTitel = trimmed_cmdout;
        if isempty(vensterTitel) && ~startsWith(cmdout, 'ErrorPS:')
            statusMsg = 'Sukses: Aktiewe venster gevind, maar het geen titel nie.';
        elseif ~isempty(vensterTitel)
            statusMsg = 'Sukses: Aktiewe venster titel gevind.';
        else
             statusMsg = 'Waarskuwing: PowerShell het geen uitvoer gegee nie.';
             vensterTitel = '';
        end
    end
else
    statusMsg = sprintf('Fout: PowerShell-bevel het misluk (Status %d). Kyk uitvoer:\n%s', status, cmdout);
    vensterTitel = '';
end

% Maak seker finale titel is skoon
if startsWith(vensterTitel, 'ErrorPS:')
    vensterTitel = '';
end

end % Einde van funksie