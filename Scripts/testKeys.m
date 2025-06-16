% 1. Kry die presiese titel van die teiken venster
targetTitle = '*new 10 - Notepad++'; % Kry dit met getActiveWindowTitleWin_v7

% 2. Bring die venster na vore
msg1 = bringWindowToFrontPS(targetTitle); % Gebruik die nuutste weergawe
disp(msg1);

% 3. Gaan na of dit suksesvol was en wag 'n bietjie
if contains(msg1, 'SuccessPS', 'IgnoreCase', true)
    pause(0.5); % Wag 500ms vir fokus om te stabiliseer

    % 4. Stuur nou die sleutels
    % msg2 = sendAltVPS_v5(); % Gebruik v5 of nuutste
    

% TOETS 2: Stuur Alt+V na Mechanics Explorer (maak seker dit is aktief)
msg2 = sendAltVPS_SendKeys(100); %Opens View
disp(msg2);

    % TOETS 1: Tik teks in Notepad++ (maak seker dit is aktief)
msg1 = sendKeystrokesPS_SendKeys('ENTER', 100); % Press enter to fit to view
disp(msg1);




 

else
    warning('Kon nie teiken venster na vore bring nie. Sleutels word nie gestuur nie.');
end



