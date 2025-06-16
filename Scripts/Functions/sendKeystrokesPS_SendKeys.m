function statusMsg = sendKeystrokesPS_SendKeys_v3(keyInput, delayMs)
% Stuur toetsaanslae of spesiale sleutels (soos 'ENTER') via SendKeys.
% Weergawe SendKeys_v3: Gebruik 'ENTER' string i.p.v. char(13).
% WAARSKUWING: Stuur na die venster wat TANS FOKUS het! SendKeys is sensitief.
%
% INSETTE:
%   keyInput   - String of char:
%                - Teks om te tik ('Hello').
%                - Die string 'ENTER' (hoof/kleinletter-onsensitief) om Enter te stuur.
%                - Ander SendKeys kodes soos '{TAB}', '%{F4}' (Alt+F4), '^s' (Ctrl+S).
%   delayMs    - Opsioneel: Pouse in ms na aksie. Verstek=50.
%
% UITSETTE:
%   statusMsg  - String: Boodskap wat sukses of fout aandui.

statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Vir onCleanup

% Gebruik onCleanup om tydelike lêer uit te vee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath));

try
    % --- Verwerk Insette na SendKeys formaat ---
    if nargin < 1
        error('keyInput argument word vereis.');
    end

    if (ischar(keyInput) || isstring(keyInput)) && strcmpi(char(keyInput), 'ENTER')
        % Vertaal 'ENTER' string (ignoreer hoof/kleinletters) na SendKeys kode
        psTextToSend = '{ENTER}';
    elseif ischar(keyInput) || isstring(keyInput)
        % Aanvaar ander strings/chars direk
        psTextToSend = char(keyInput);
        % Nota: Vir kombinasies soos Ctrl+S, moet die inset self '^s' wees.
        % Vir letterlike +, ^, %, ~, (, ), {, } moet hulle in {} wees, bv. '{+}'.
        % Hierdie funksie doen NIE daardie komplekse vertaling/ontsnapping nie.
    else
        error('keyInput moet ''n string of karaktervektor wees (bv. ''Hello'', ''ENTER'', ''^c'').');
    end

    if nargin < 2 || isempty(delayMs); delayMs = 50; else; delayMs = floor(max(0, delayMs)); end

    % --- Genereer tydelike lêerpad ---
    ps1FilePath = [tempname, '.ps1'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath)); % Herroep met finale pad

    % --- Definieer PowerShell Skrip (Sonder escaping) ---
    psScriptLines = {
        % Parameter blok
        'param('
        '    [Parameter(Mandatory=$true)][AllowEmptyString()][string]$textToSend,' % Argument naam
        '    [Parameter(Mandatory=$true)][int]$delayMs'
        ');'
        % Onderdruk ander strome
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'
        '$Error.Clear();'
        '$output = "ErrorPS: Initial state.";'

        'try {'
        '    Add-Type -AssemblyName System.Windows.Forms;'
        '    # Stuur die teks/kode direk soos ontvang van MATLAB'
        '    [System.Windows.Forms.SendKeys]::SendWait($textToSend);'
        '    if ($delayMs -gt 0) { Start-Sleep -Milliseconds $delayMs; }'
        '    $output = "SuccessPS: SendKeys executed for [$textToSend].";'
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

    % --- Bou system bevel ---
    quotedPs1Path = ['"', ps1FilePath, '"'];
    % Haal die teks/kode aan wat gestuur moet word
    escapedPsTextToSend = strrep(psTextToSend, '"', '`"'); % Ontsnap net dubbel quotes vir PS arg
    quotedPsTextToSend = ['"', escapedPsTextToSend, '"'];
    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s -textToSend %s -delayMs %d', ...
                      quotedPs1Path, quotedPsTextToSend, delayMs); % Parameter naam verander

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