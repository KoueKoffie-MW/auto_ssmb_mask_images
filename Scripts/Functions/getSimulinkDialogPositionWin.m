function [posisie, grootte, statusMsg] = getSimulinkDialogPositionWin_v2(vensterTitel)
% Probeer die skermposisie van 'n venster kry via sy titel (Windows-spesifiek).
% Weergawe 2: Gebruik Base64 encoding en onderdruk Progress/Information strome.
%
% INSETTE:
%   vensterTitel - String: Die presiese titel van die venster soos dit in
%                    Windows verskyn.
%
% UITSETTE:
%   posisie      - [links, bo] koördinate van die venster se boonste linkerhoek.
%                  Gee [] terug as venster nie gevind word nie of 'n fout opduik.
%   grootte      - [breedte, hoogte] van die venster.
%                  Gee [] terug as venster nie gevind word nie of 'n fout opduik.
%   statusMsg    - String: Boodskap wat sukses of die fout aandui.
%
% VOORBEELD:
%   % Kry eers die presiese titel, bv. met getActiveWindowTitleWin_v7()
%   % titel = 'Block Parameters: Gain1'; % Jou spesifieke titel
%   % [pos, sz, msg] = getSimulinkDialogPositionWin_v2(titel);
%   % if ~isempty(pos)
%   %    fprintf('Venster gevind by [%d, %d] met grootte [%d, %d]\n', pos(1), pos(2), sz(1), sz(2));
%   % else
%   %    disp(msg);
%   % end

posisie = [];
grootte = [];
statusMsg = 'Onbekende fout.';

if isempty(vensterTitel) || ~ischar(vensterTitel) && ~isstring(vensterTitel)
    statusMsg = 'Fout: Venstertitel moet ''n geldige string wees.';
    return;
end
vensterTitel = char(vensterTitel); % Maak seker dis char array

% Escape enkel-aanhalingstekens in vensterTitel vir PowerShell se string definisie
% Elke ' word ''
escapedVensterTitel = strrep(vensterTitel, '''', '''''');

% PowerShell script lines as cell array
psScriptLines = {
    % Definieer die titel as 'n PowerShell veranderlike (ontsnap vir enkel-quotes)
    sprintf('$windowTitle = ''%s'';', escapedVensterTitel) % <<< Titel word hier ingevoeg

    % Suppress Progress and Information streams
    '$ProgressPreference = ''SilentlyContinue'';'
    '$InformationPreference = ''SilentlyContinue'';'

    % C# code for Win32 functions
    '$csCode = @"'
    'using System;'
    'using System.Runtime.InteropServices;'
    'using System.Text;'
    'public class Win32 {'
    '    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);' % Korrekte quotes
    '    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }'
    '    [DllImport("user32.dll", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);' % Korrekte quotes
    '}'
    '"@;'
    'Add-Type -TypeDefinition $csCode -ErrorAction SilentlyContinue;'
    '$Error.Clear();'
    '$output = $null;' % Initialize output

    % Find window and get rectangle (using $windowTitle defined above)
    '$hwnd = [Win32]::FindWindow([NullString]::Value, $windowTitle);'
    'if ($hwnd -ne [IntPtr]::Zero) {'
    '    $rect = New-Object Win32+RECT;'
    '    if ([Win32]::GetWindowRect($hwnd, [ref]$rect)) {'
    '        $output = ("{0},{1},{2},{3}" -f $rect.Left, $rect.Top, $rect.Right, $rect.Bottom);' % Assign coords string
    '    } else {'
    '        $output = "ErrorPS: Could not get window rect.";'
    '    }'
    '} else {'
    '    $output = "ErrorPS: Window not found with title [$($windowTitle)].";' % Include title in error
    '}'
    'if ($Error.Count -gt 0 -and ($output -eq $null -or $output -notlike "ErrorPS:*")) {'
    '   $output = "ErrorPS: $($Error[0].ToString())"; ' % Rapporteer eerste PS fout
    '}'
    'Write-Output $output;' % Write final result
    };

% Verbind lyne
fullPsScript = strjoin(psScriptLines, sprintf('\n'));

try
    % Enkodeer vir PowerShell
    utf16Bytes = unicode2native(fullPsScript, 'UTF-16LE');
    base64Script = matlab.net.base64encode(utf16Bytes);
    command = sprintf('powershell -NoProfile -EncodedCommand %s', base64Script);
catch ME_encode
     statusMsg = sprintf('Fout tydens enkodering van PowerShell bevel: %s', ME_encode.message);
     return;
end

% --- Voer uit en verwerk ---
[status, cmdout] = system(command);

if status == 0
    trimmed_cmdout = strtrim(cmdout);
    % Kyk vir ons spesifieke foute
    if startsWith(trimmed_cmdout, 'ErrorPS:')
        statusMsg = trimmed_cmdout;
    % Kyk vir CLIXML as fallback
    elseif contains(trimmed_cmdout, '#< CLIXML')
         statusMsg = 'Waarskuwing: CLIXML ontvang. Probeer data onttrek.';
         coordsMatch = regexp(cmdout, '(\-?\d+),(\-?\d+),(\-?\d+),(\-?\d+)', 'tokens', 'once'); % Soek na 4 getalle
         if ~isempty(coordsMatch)
             try
                 coords = str2double(coordsMatch);
                 links = coords(1); bo = coords(2); regs = coords(3); onder = coords(4);
                 posisie = [links, bo];
                 grootte = [regs - links, onder - bo];
                 statusMsg = 'Sukses: Venster gevind (uit CLIXML onttrek).';
             catch
                 statusMsg = 'Waarskuwing: CLIXML ontvang, kon nie koördinate onttrek nie.';
             end
         else
             statusMsg = 'Waarskuwing: CLIXML ontvang, kon nie koördinate onttrek nie.';
         end
    % Kyk vir ander PowerShell foute
    elseif contains(trimmed_cmdout, ' : ', 'IgnoreCase', true) && (contains(trimmed_cmdout, 'Exception', 'IgnoreCase', true) || contains(trimmed_cmdout, 'Error', 'IgnoreCase', true))
         statusMsg = sprintf('Fout: PowerShell het ''n fout gerapporteer. Uitvoer:\n%s', cmdout);
    else % Aanvaar dit is die koördinaat string "links,bo,regs,onder"
         try
            coords = str2double(strsplit(trimmed_cmdout, ','));
            if numel(coords) == 4 && all(~isnan(coords))
                links = coords(1); bo = coords(2); regs = coords(3); onder = coords(4);
                posisie = [links, bo];
                grootte = [regs - links, onder - bo];
                statusMsg = 'Sukses: Venster gevind.';
            else
                statusMsg = 'Fout: Kon nie koördinate uit PowerShell-uitvoer lees nie.';
            end
         catch ME_parse
            statusMsg = sprintf('Fout tydens verwerking van uitvoer: %s (%s)', ME_parse.message, trimmed_cmdout);
         end
    end
else
    statusMsg = sprintf('Fout: PowerShell-bevel het misluk (Status %d). Kyk uitvoer:\n%s', status, cmdout);
end

% Maak seker uitsette is leeg as status nie suksesvol was nie
if ~contains(statusMsg, 'Sukses')
    posisie = [];
    grootte = [];
end

end % Einde van funksie