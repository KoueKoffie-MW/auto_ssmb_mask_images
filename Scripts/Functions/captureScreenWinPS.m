function [img, statusMsg] = captureScreenWinPS(roi)
% Vang 'n deel van die skerm vas deur 'n tydelike PowerShell skriplêer te
% skep en uit te voer wat Windows API gebruik. Stoor na tydelike beeldlêer.
% Weergawe 3: Gebruik dubbel-aanhalingstekens vir lêerpaaie in system().
%
% INSETTE:
%   roi - Opsioneel. 'n 4-element vektor [links, bo, breedte, hoogte] wat die
%         area spesifiseer om vas te vang (in skerm koördinate, bo-linkerhoek = 0,0).
%         Indien nie verskaf nie of leeg [], word die hele primêre skerm vasgevang.
%
% UITSETTE:
%   img       - MATLAB beeld matriks [hoogte, breedte, 3] (uint8 RGB).
%             Gee [] terug as 'n fout opduik.
%   statusMsg - String: Boodskap wat sukses of die fout aandui.

img = [];
statusMsg = 'Onbekende fout.';
ps1FilePath = ''; % Initialiseer vir onCleanup
pngFilePath = ''; % Initialiseer vir onCleanup

% Gebruik onCleanup om te verseker tydelike lêers word uitgevee
cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath, pngFilePath));

try
    % --- Stap 1: Bepaal area (ROI) ---
    if nargin < 1 || isempty(roi)
        screenSize = get(0, 'ScreenSize'); % [links, onder, breedte, hoogte]
        roi_actual = [0, 0, screenSize(3), screenSize(4)]; % [links, bo, breedte, hoogte]
        statusMsg = sprintf('Vang volle primêre skerm vas (%d x %d).', roi_actual(3), roi_actual(4));
    else
        if numel(roi) == 4 && all(isnumeric(roi)) && all(isfinite(roi)) && roi(3)>0 && roi(4)>0
            roi_actual = floor(roi);
            if roi_actual(1) < 0; roi_actual(1) = 0; end
            if roi_actual(2) < 0; roi_actual(2) = 0; end
            statusMsg = sprintf('Vang area vas [%d,%d,%d,%d].', roi_actual(1), roi_actual(2), roi_actual(3), roi_actual(4));
        else
            error('Ongeldige roi gespesifiseer. Moet [links, bo, breedte>0, hoogte>0] wees.');
        end
    end

    % --- Stap 2: Genereer tydelike lêerpaaie ---
    ps1FilePath = [tempname, '.ps1'];
    pngFilePath = [tempname, '.png'];
    cleanupObj = onCleanup(@() cleanupTempFiles(ps1FilePath, pngFilePath)); % Herroep met finale paaie

    % --- Stap 3: Definieer PowerShell Skrip (met param blok) ---
    % (PowerShell skrip self bly dieselfde as in v2)
    psScriptLines = {
        'param([Parameter(Mandatory=$true)][int]$roi_x, [Parameter(Mandatory=$true)][int]$roi_y, [Parameter(Mandatory=$true)][int]$roi_w, [Parameter(Mandatory=$true)][int]$roi_h, [Parameter(Mandatory=$true)][string]$tempFilePath);'
        '$ProgressPreference = ''SilentlyContinue'';'
        '$InformationPreference = ''SilentlyContinue'';'
        'Add-Type -AssemblyName System.Drawing;'
        '$csCode = @"'
        'using System;'
        'using System.Runtime.InteropServices;'
        '[StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }'
        'public class Win32 {'
        '    [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hWnd);'
        '    [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);'
        '    [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr hDC);'
        '    [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr hDC);'
        '    [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleBitmap(IntPtr hDC, int nWidth, int nHeight);'
        '    [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr hObject);'
        '    [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr hDC, IntPtr hgdiobj);'
        '    [DllImport("gdi32.dll")] public static extern bool BitBlt(IntPtr hdcDest, int nXDest, int nYDest, int nWidth, int nHeight, IntPtr hdcSrc, int nXSrc, int nYSrc, uint dwRop);'
        '    public const uint SRCCOPY = 0x00CC0020;'
        '}'
        '"@;'
        'Add-Type -TypeDefinition $csCode -ErrorAction SilentlyContinue;'
        '$Error.Clear();'
        '$output = "ErrorPS: Unspecified error during execution.";'
        '$hBitmap = [IntPtr]::Zero; $hOldBitmap = [IntPtr]::Zero; $hdcMem = [IntPtr]::Zero; $hdcScreen = [IntPtr]::Zero; $dotNetBitmap = $null;'
        'try {'
        '    $hwndScreen = [IntPtr]::Zero;'
        '    $hdcScreen = [Win32]::GetDC($hwndScreen);'
        '    if ($hdcScreen -eq [IntPtr]::Zero) { throw "Could not get screen DC."; }'
        '    $hdcMem = [Win32]::CreateCompatibleDC($hdcScreen);'
        '    if ($hdcMem -eq [IntPtr]::Zero) { throw "Could not create memory DC."; }'
        '    $hBitmap = [Win32]::CreateCompatibleBitmap($hdcScreen, $roi_w, $roi_h);'
        '    if ($hBitmap -eq [IntPtr]::Zero) { throw "Could not create compatible bitmap."; }'
        '    $hOldBitmap = [Win32]::SelectObject($hdcMem, $hBitmap);'
        '    if ($hOldBitmap -eq [IntPtr]::Zero) { throw "Could not select bitmap into memory DC."; }'
        '    $successBlt = [Win32]::BitBlt($hdcMem, 0, 0, $roi_w, $roi_h, $hdcScreen, $roi_x, $roi_y, [Win32]::SRCCOPY);'
        '    if (-not $successBlt) { throw "BitBlt failed."; }'
        '    $dotNetBitmap = [System.Drawing.Image]::FromHbitmap($hBitmap);'
        '    $dotNetBitmap.Save($tempFilePath, [System.Drawing.Imaging.ImageFormat]::Png);'
        '    $output = "SuccessPS";'
        '} catch {'
        '    $output = "ErrorPS: $($_.Exception.Message)";'
        '} finally {'
        '    if ($dotNetBitmap -ne $null) { $dotNetBitmap.Dispose(); }'
        '    if ($hdcMem -ne [IntPtr]::Zero) {'
        '        if ($hOldBitmap -ne [IntPtr]::Zero) { [Win32]::SelectObject($hdcMem, $hOldBitmap); }'
        '    }'
        '    if ($hBitmap -ne [IntPtr]::Zero) { [Win32]::DeleteObject($hBitmap); }'
        '    if ($hdcMem -ne [IntPtr]::Zero) { [Win32]::DeleteDC($hdcMem); }'
        '    if ($hdcScreen -ne [IntPtr]::Zero) { [Win32]::ReleaseDC($hwndScreen, $hdcScreen); }'
        '}'
        'Write-Output $output;'
        };

    % --- Stap 4: Skryf PS1 lêer ---
    fullPsScript = strjoin(psScriptLines, sprintf('\n'));
    fid = fopen(ps1FilePath, 'w', 'n', 'UTF-8');
    if fid == -1; error('Kon nie tydelike PowerShell skrip lêer skep nie: %s', ps1FilePath); end
    fprintf(fid, '%s', fullPsScript);
    fclose(fid);

    % --- Stap 5: Bou en voer system bevel uit met -File ---
    % GEBRUIK DUBBEL-AANHALINGSTEKENS vir paaie
    quotedPs1Path = ['"', ps1FilePath, '"']; % <<< GEBRUIK DUBBEL ""
    quotedPngPath = ['"', pngFilePath, '"']; % <<< GEBRUIK DUBBEL ""

    % Bou bevel om lêer uit te voer en argumente posisioneel deur te gee
    command = sprintf('powershell -NoProfile -ExecutionPolicy Bypass -File %s %d %d %d %d %s', ...
                      quotedPs1Path, roi_actual(1), roi_actual(2), roi_actual(3), roi_actual(4), quotedPngPath);

catch ME_setup
    statusMsg = sprintf('Fout tydens opstel/skryf van PS1 lêer: %s', ME_setup.message);
    warning(statusMsg);
    return;
end

% --- Stap 6: Voer PowerShell uit ---
try
    [status, cmdout] = system(command);
catch ME_system
    statusMsg = sprintf('Fout tydens uitvoer van system() bevel: %s', ME_system.message);
    warning(statusMsg);
    img = [];
    return;
end

% --- Stap 7: Verwerk Resultate ---
% (Resultaatverwerking bly dieselfde as in v2)
trimmed_cmdout = strtrim(cmdout);
if status == 0 && contains(trimmed_cmdout, 'SuccessPS')
     if exist(pngFilePath, 'file') == 2
        pause(0.1); % Klein pouse
        try
            img = imread(pngFilePath);
            statusMsg = 'Sukses: Skermbeeld vasgevang en gelees via PS lêer.';
        catch ME_read
            statusMsg = sprintf('Fout: Kon nie beeldlêer lees nie (%s): %s', pngFilePath, ME_read.message); img = [];
        end
     else
        statusMsg = sprintf('Fout: PowerShell het sukses gerapporteer, maar beeldlêer (%s) nie gevind nie.', pngFilePath); img = [];
     end
elseif status == 0 && startsWith(trimmed_cmdout, 'ErrorPS:')
     statusMsg = trimmed_cmdout; img = [];
else
     statusMsg = sprintf('Fout: PowerShell-bevel (-File) het misluk (Status %d) of onverwagte uitvoer gegee. Uitvoer:\n%s', status, cmdout); img = [];
end

% Vee lêers uit (onCleanup is primêr, maar ons kan hier ook probeer)
cleanupTempFiles(ps1FilePath, pngFilePath);

end % Einde van hoof funksie

% --- Hulpfunksie vir Skoonmaak ---
function cleanupTempFiles(ps1Path, pngPath)
    if ~isempty(ps1Path) && exist(ps1Path, 'file') == 2
        try; delete(ps1Path); catch; end % Vee PS1 uit
    end
    if ~isempty(pngPath) && exist(pngPath, 'file') == 2
        try; delete(pngPath); catch; end % Vee PNG uit
    end
end

% --- VOORBEELD GEBRUIK ---
% % Volle skerm:
% [img1, msg1] = captureScreenWinPS_v3(); % Roep v3
% if ~isempty(img1); figure; imshow(img1); title(msg1); else; disp(msg1); end
%
% % Spesifieke area:
% roi = [100, 150, 300, 200]; % [links, bo, breedte, hoogte]
% [img2, msg2] = captureScreenWinPS_v3(roi); % Roep v3
% if ~isempty(img2); figure; imshow(img2); title(msg2); else; disp(msg2); end