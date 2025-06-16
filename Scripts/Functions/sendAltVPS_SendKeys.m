function statusMsg = sendAltVPS_SendKeys(delayMs)
% Stuur die Alt+V sleutelkombinasie deur PowerShell + .NET SendKeys te gebruik.
% Weergawe SendKeys_v1
% WAARSKUWING: Stuur na die venster wat TANS FOKUS het! SendKeys is sensitief.
%
% INSETTE:
%   delayMs    - Opsioneel: Pouse in ms na die aksie. Verstek=50.
%
% UITSETTE:
%   statusMsg  - String: Boodskap wat sukses of fout aandui.

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Valideer Insette ---
     if nargin < 1 || isempty(delayMs); delayMs = 50; else; delayMs = floor(max(0, delayMs)); end

    % --- Genereer tydelike lêerpad ---
    ps1FilePath = [tempname, '.ps1'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath)); % Herroep met finale pad

    % --- Definieer PowerShell Skrip (met SendKeys vir Alt+V) ---
    psScriptLines = {
        % Parameter blok
        'param('
        '    [Parameter(Mandatory=$true)][int]$delayMs'
        ');'
        % Onderdruk ander strome
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'
        '$Error.Clear();'
        '$output = "ErrorPS: Initial state.";'

        'try {'
        '    # Laai Windows Forms assembly'
        '    Add-Type -AssemblyName System.Windows.Forms;'
        '    # Stuur Alt+V (% = Alt, v = V)'
        '    [System.Windows.Forms.SendKeys]::SendWait("%v");'
        '    # Wag n kort rukkie'
        '    if ($delayMs -gt 0) { Start-Sleep -Milliseconds $delayMs; }'
        '    $output = "SuccessPS: SendKeys executed for Alt+V.";' %  Sukses
        '} catch {'
        '    $output = "ErrorPS: SendKeys Exception: $($_.Exception.Message)";'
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
try; [status, cmdout] = system(command); catch ME_system; statusMsg = sprintf('Fout tydens system(): %s', ME_system.message); warning(statusMsg); return; end

% --- Verwerk Resultate ---
trimmed_cmdout = strtrim(cmdout);
if status == 0 && contains(trimmed_cmdout, 'SuccessPS'); statusMsg = trimmed_cmdout;
elseif contains(cmdout, 'Add-Type') && contains(cmdout, ' : Error'); statusMsg = sprintf('Fout: Add-Type het misluk...\n%s', cmdout);
elseif status == 0 && startsWith(trimmed_cmdout, 'ErrorPS:'); statusMsg = trimmed_cmdout;
else; statusMsg = sprintf('Fout: PS bevel misluk (Status %d) of onverwagte uitvoer. Uitvoer:\n%s', status, cmdout); end

% Vee lêer uit
cleanupTempFiles(ps1FilePath);

end % Einde van hoof funksie

% --- Hulpfunksie vir Skoonmaak ---
function cleanupTempFiles(ps1Path)
    if ~isempty(ps1Path) && exist(ps1Path, 'file') == 2; try; delete(ps1Path); catch; end; end
end