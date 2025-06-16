function statusMsg = setWindowPosSizePS(windowTitle, newX, newY, newWidth, newHeight)
% Verander 'n venster se posisie en grootte mbv sy titel.
% Gebruik PowerShell + WinAPI (FindWindow, MoveWindow). Werk slegs op Windows.
%
% INSETTE:
%   windowTitle - String: Die presiese titel van die venster.
%   newX        - Numeries: Nuwe linker X-koördinaat (pixels vanaf skerm links).
%   newY        - Numeries: Nuwe boonste Y-koördinaat (pixels vanaf skerm bo).
%   newWidth    - Numeries: Nuwe breedte van die venster (pixels, moet > 0 wees).
%   newHeight   - Numeries: Nuwe hoogte van die venster (pixels, moet > 0 wees).
%
% UITSETTE:
%   statusMsg   - String: Boodskap wat sukses of die fout aandui.
%
% VOORBEELD:
%   titel = 'new 10 - Notepad++'; % Kry eers die regte titel
%   % Skuif na X=50, Y=100 en verander grootte na 600x400
%   msg = setWindowPosSizePS(titel, 50, 100, 600, 400);
%   disp(msg);

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Valideer Insette ---
    if nargin ~= 5
        error('Vyf inset argumente word vereis: windowTitle, newX, newY, newWidth, newHeight.');
    end
    if isempty(windowTitle) || (~ischar(windowTitle) && ~isstring(windowTitle))
         error('windowTitle moet ''n geldige, nie-leë string wees.');
    end
    if ~all(cellfun(@(x) isnumeric(x) && isscalar(x) && isfinite(x), {newX, newY, newWidth, newHeight}))
        error('newX, newY, newWidth, newHeight moet geldige skaleer numeriese waardes wees.');
    end
     if newWidth <= 0 || newHeight <= 0
         error('newWidth en newHeight moet groter as 0 wees.');
     end
    windowTitle = char(windowTitle);
    % Rond af na heelgetalle
    newX = floor(newX); newY = floor(newY); newWidth = floor(newWidth); newHeight = floor(newHeight);

    % --- Genereer tydelike lêerpad ---
    ps1FilePath = [tempname, '.ps1'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath)); % Herroep met finale pad

    % --- Definieer PowerShell Skrip (met param blok) ---
    psScriptLines = {
        % Parameter blok
        'param('
        '    [Parameter(Mandatory=$true)][string]$windowTitle,'
        '    [Parameter(Mandatory=$true)][int]$newX,'
        '    [Parameter(Mandatory=$true)][int]$newY,'
        '    [Parameter(Mandatory=$true)][int]$newWidth,'
        '    [Parameter(Mandatory=$true)][int]$newHeight'
        ');'
        % Onderdruk ander strome
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'
        % Definieer WinAPI funksies
        '$csCode = @"'
        'using System; using System.Runtime.InteropServices;'
        'public class Win32 {'
        '    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);'
        '    [DllImport("user32.dll", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);'
        '}'
        '"@;'
        'Add-Type -TypeDefinition $csCode;' % Geen SilentlyContinue
        '$Error.Clear();'
        '$output = "ErrorPS: Initial state.";'
        '$hwnd = [IntPtr]::Zero;'

        'try {'
        '    $hwnd = [Win32]::FindWindow([NullString]::Value, $windowTitle);'
        '    if ($hwnd -ne [IntPtr]::Zero) {'
        '        # Probeer venster skuif/hergrootte (bRepaint = $true)'
        '        $success = [Win32]::MoveWindow($hwnd, $newX, $newY, $newWidth, $newHeight, $true);'
        '        if ($success) {'
        '            $output = "SuccessPS: MoveWindow called for [$($windowTitle)] to [X:$($newX),Y:$($newY),W:$($newWidth),H:$($newHeight)].";'
        '        } else {'
        '            $lastError = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error();'
        '            $output = "ErrorPS: MoveWindow failed for [$($windowTitle)]. Win32 Error Code: $lastError.";'
        '        }'
        '    } else {'
        '        $output = "ErrorPS: Window not found with title [$($windowTitle)].";'
        '    }'
        '} catch {'
        '    $output = "ErrorPS: Exception during API calls for [$($windowTitle)]: $($_.Exception.Message)";'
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

    % --- Bou system bevel ---
    quotedPs1Path = ['"', ps1FilePath, '"'];
    % Haal titel aan
    escapedTitleArg = strrep(windowTitle, '"', '`"');
    quotedTitleArg = ['"', escapedTitleArg, '"'];

    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s -windowTitle %s -newX %d -newY %d -newWidth %d -newHeight %d', ...
                      quotedPs1Path, quotedTitleArg, newX, newY, newWidth, newHeight);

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