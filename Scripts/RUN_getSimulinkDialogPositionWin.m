% Hier is die fokus op twee verskillende plekke om fotos vas te vang 1. In
% die mechanics explorer en 2. in die File Solid Block - Elkeen het sy doel


modelName = 'SUV_colored'; % Vervang met jou model se naam
% blockPath = [modelName, '/SUV_SSMB/Exterior/Subsystem26/Internal Cabin']; % Vervang met die korrekte pad
% blockHandle = get_param(blockPath, 'Handle');


set_param(modelName, 'SimulationCommand', 'update'); % This compiles model and makes the ME the top window
explorerTitle = ['Mechanics Explorers - Mechanics Explorer-', modelName]; % Hardcoded would need to be updated for R25a onwards
msgBring = bringWindowToFrontPS(explorerTitle);
disp(msgBring);

%% Resize ME window
% 1. Kry eers die presiese titel van die venster wat jy wil verander
% explorerTitle; % Previously defined

% 2. Definieer die nuwe posisie en grootte
%    Skuif na X=10, Y=20 en maak dit 800 pixels breed en 600 pixels hoog
newLeft = 10;
newTop = 20;
newWidth = 800*2.0;
newHeight = 600*2.0;

% 3. Roep die funksie
statusMsg = setWindowPosSizePS(explorerTitle, newLeft, newTop, newWidth, newHeight);
disp(statusMsg);

% 4. Gaan na of dit gewerk het
if contains(statusMsg, 'SuccessPS')
    disp('Venster suksesvol geskuif/hergrootte.');
else
    warning('Kon nie venster verander nie.');
end

%% Adjust zoom


% tic
pause(1);
% toc
% Stuur Alt+V na Mechanics Explorer 
msg2 = sendAltVPS_SendKeys(100); %Opens View
disp(msg2);
    % Tik ENTER in Mechanics Explorer 
msg1 = sendKeystrokesPS_SendKeys('ENTER', 100); % Press enter to fit to view
disp(msg1);

%% Capture ME Image
roi = [newLeft, newTop, newWidth, newHeight]*1.5; % [links, bo, breedte, hoogte]
roi = [newLeft+20, newTop+110, newWidth-20*2, newHeight-110-50 ]*1.5; % adjust size to only capture relevant area
[img, msg] = captureScreenWinPS(roi);
if ~isempty(img)
    figure;
    imshow(img);
    imwrite(img, 'my_screen_region_ME.png');
    title(sprintf('Area Vasgevang [L:%d, T:%d, W:%d, H:%d] (PowerShell Metode)', roi));
else
    disp(['Foutboodskap: ', msg]);
end

% %% Open File Solid Block
% 
% % Probeer om die blok oop te maak
% try
%     open_system(blockHandle);
%     disp(['open_system() geroep vir blok: ', getfullname(blockHandle)]);
%     pause(1)
% catch ME
%     warning('Kon nie open_system() uitvoer nie: %s', ME.message);
% end
%  %% Kry die aktiewe venster se titel
% [titel, msg] = getActiveWindowTitleWin();
% disp(msg);
% disp(['Die aktiewe venster se titel is: "', titel, '"']);
% 
% %% Bepaal die groote en posisie van die File Solid Blok
% % VERVANG hierdie titel met die een wat jy sien!
% werklikeTitel = titel;
% [pos, sz, msg] = getSimulinkDialogPositionWin(werklikeTitel);
% disp(msg);
% if ~isempty(pos)
%     disp(['Posisie (links, bo): ', num2str(pos)]);
%     disp(['Grootte (breedte, hoogte): ', num2str(sz)]);
% end
% 
% %% Capture File Solid Block Image
% roi = [pos ,sz]; % [links, bo, breedte, hoogte]
% roi = [roi(1)+roi(3)/2+10, roi(2)+152, roi(3)/2-10-10, roi(4)-152-40 ]; % adjust size to only capture relevant area
% [img, msg] = captureScreenWinPS(roi);
% if ~isempty(img)
%     figure;
%     imshow(img);
%     imwrite(img, 'my_screen_region_FSBlock.png');
%     title(sprintf('Area Vasgevang [L:%d, T:%d, W:%d, H:%d] (PowerShell Metode)', roi));
% else
%     disp(['Foutboodskap: ', msg]);
% end