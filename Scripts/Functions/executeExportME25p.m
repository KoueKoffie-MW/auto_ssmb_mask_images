function [processedCount, skippedCount, totalTime] = executeExportME25p(config)
% Orkesstreer die REKURSIEWE proses om maskerprente te genereer deur
% Mechanics Explorer (ME) skermknippies te gebruik.
% WERK OP 'N KOPIE VAN DIE MODEL vir veiligheid.
% Lêername gebaseer op VOLLE PAD van substelsel.

    startTime = tic;
    processedCount = 0;
    skippedCount = 0;
    modelNeedsSaving = false; % Vir die oorspronklike model se masker opdaterings

    baseModelName = config.modelName; % Stoor oorspronklike naam
    tempModelName = [baseModelName '_TempCopyForME']; % Naam vir kopie

    maskUpdatesToDo = {}; % Stoor {targetPath, imageFileName} pare

    % --- Skep en Laai Model Kopie ---
    fprintf('\n--- Skep Tydelike Model Kopie ---\n');
    try
        % Maak seker oorspronklike is gelaai om te kopieer
        if isempty(find_system('SearchDepth', 0, 'Name', baseModelName))
            fprintf('  Laai oorspronklike model: %s...\n', baseModelName); load_system(baseModelName);
        end
        % Vee ou kopie uit as dit bestaan
        if exist([tempModelName '.slx'], 'file')
             fprintf('  Vee bestaande ou kopie uit: %s.slx\n', tempModelName);
             delete([tempModelName '.slx']);
        end
         if ~isempty(find_system('SearchDepth', 0, 'Name', tempModelName)) % As dit reeds gelaai is
              fprintf('  Maak bestaande ou kopie toe...\n');
              close_system(tempModelName, 0);
         end

        fprintf('  Stoor kopie as: %s...\n', tempModelName);
        save_system(baseModelName, tempModelName);
        fprintf('  Laai kopie: %s...\n', tempModelName);
        load_system(baseModelName);
        load_system(tempModelName);
        fprintf('  Werk nou op kopie: %s\n', tempModelName);
        % Stel currentConfig om na kopie te wys vir interne opdragte
        currentConfig.modelName = tempModelName; % !!! Belangrik vir interne logika !!!
    catch ME_copy
        error('Kon nie tydelike model kopie skep of laai nie: %s', ME_copy.message);
    end

    % --- Maak seker ons kan kopie sluit/uitvee aan einde ---
    cleanupObj = onCleanup(@() cleanupCopy(tempModelName)); % Maak seker kopie word uitgevee

    % --- Kry Skermgrootte ---
    screenSize = get(0, 'ScreenSize'); screenW = screenSize(3); screenH = screenSize(4);
    fprintf('Skermgrootte bespeur: %d x %d\n', screenW, screenH);

    % --- VIND ALLE RELEVANTE MEETKUNDE BLOKKE (in Kopie) ---
    fprintf('\n--- Vind Alle Meetkunde Blokke in Kopie (Vereenvoudigde Soektog) ---\n');
    allGeoBlockPaths_InCopy = {};
    try
        geometryBlockTypes = {
            sprintf('sm_lib/Body Elements/File Solid'), sprintf('sm_lib/Body Elements/Brick Solid'), ...
            sprintf('sm_lib/Body Elements/Cylinder Solid'), sprintf('sm_lib/Body Elements/Sphere Solid'), ...
            sprintf('sm_lib/Body Elements/Extruded Solid'), sprintf('sm_lib/Body Elements/Revolved Solid') };
        for i_geom = 1:length(geometryBlockTypes) % Gebruik ander lus-indeks
            % Soek in die KOPIE
            foundBlocks = find_system(tempModelName, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'ReferenceBlock', geometryBlockTypes{i_geom});
            allGeoBlockPaths_InCopy = [allGeoBlockPaths_InCopy; foundBlocks]; %#ok<AGROW>
        end
        fprintf('  Gevind %d potensiële meetkunde blokke in kopie.\n', length(allGeoBlockPaths_InCopy));
        if isempty(allGeoBlockPaths_InCopy), warning('Geen meetkunde blokke gevind in kopie nie. Proses gestop.'); 
            return; 
        end % Stop hier - cleanupObj sal loop
    catch ME_find
        error('Kon nie meetkunde blokke in kopie vind nie: %s', ME_find.message); % Fout hier - cleanupObj sal loop
    end

    % --- KOMMENTARIEËR GEVINDDE BLOKKE UIT (in Kopie) ---
    % Stoor oorspronklike state net vir ingeval ons dit nodig het vir herstel binne die lus
    set_param(tempModelName, 'SimulationCommand', 'update'); pause(1.0); % Update kopie nog met blokke in
    originalCommentStates_InCopy = containers.Map('KeyType','char','ValueType','char');
    fprintf('\n--- Kommentarieër Gevindde Meetkunde Blokke Uit (in Kopie) ---\n');
    try
        for i_comment = 1:length(allGeoBlockPaths_InCopy) % Gebruik ander lus-indeks
            blockPathInCopy = allGeoBlockPaths_InCopy{i_comment};
            originalCommentStates_InCopy(blockPathInCopy) = get_param(blockPathInCopy, 'Commented'); % Stoor oorspronklike staat van kopie
            set_param(blockPathInCopy, 'Commented', 'on');
        end
        fprintf('%d meetkunde blokke in kopie is tydelik uitgekommentarieër.\n', length(allGeoBlockPaths_InCopy));
        % set_param(tempModelName, 'SimulationCommand', 'update'); pause(0.5); % Update die kopie
    catch ME_comment_all
         fprintf('!! Fout met uitkommentarieër in kopie: %s\n', ME_comment_all.message);
         % cleanupObj sal outomaties loop wanneer funksie verlaat word
         error('Kon nie voortgaan nie.');
    end
% set_param(tempModelName, 'SimulationCommand', 'update'); pause(1.0); % Update kopie
    % <<< NUUT: Gebruiker Interaksie vir Parts Tree (SLEGS EEN KEER) >>>
        fprintf('\n--- Gebruiker Aksie Vereis --- \n');
        msg = sprintf([...
            'Bring asseblief die Mechanics Explorer venster vir\n''%s''\nna vore ',...
            '(dit mag dalk leeg lyk of net die oorsprong wys).\n\n',...
            'MAAK ASSEBLIEF NOU DIE MODEL-BOOMSTRUKTUUR (parts tree) AAN DIE LINKERKANT TOE.\n\n',...
            'Die boom moet toe bly vir die res van die proses.\n\n',...
            'Klik OK hier wanneer reg om voort te gaan met beeld vaslê.'], ...
            tempModelName); % Wys die naam van die kopie model
        uiwait(msgbox(msg, 'Aksie Vereis', 'warn'));
        fprintf('  Gaan voort na gebruiker bevestiging...\n');
        pause(1.0); % Gee tyd na OK geklik is
        % <<< EINDE NUUT >>>

    % --- Vind Teiken Substelsels (Paaie is dieselfde) ---
    fprintf('\n--- Vind Teiken Substelsels (Paaie van Oorspronklike) ---\n');
    modelRoot = bdroot(baseModelName); % Gebruik oorspronklike vir pad-definisies
    subsystemPaths = find_system(modelRoot, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'BlockType', 'SubSystem');
    targetPaths = [{modelRoot}; subsystemPaths]; % Gebruik paaie relatief tot oorspronklike
    fprintf('Gevind %d substelsels.\n', length(subsystemPaths));

    % --- VERWERK ELKE TEIKEN SUBSTELSEL (Loop deur paaie, werk op kopie) ---
    fprintf('\n--- Verwerk Teiken Substelsels (Werk op Kopie) ---\n');
    numTargets = length(targetPaths);

    for i = 1:numTargets % Hooflus
        % <<< DEBUG: Groot try-catch om die lus >>>
        try
            currentTargetPath = targetPaths{i}; % Pad relatief tot oorspronklike modelnaam
            currentTargetPathInCopy = strrep(currentTargetPath, baseModelName, tempModelName); % Pad in die kopie

            isRootTarget = strcmp(currentTargetPath, modelRoot);
            try % Kry naam uit kopie
                targetDisplayName = get_param(currentTargetPathInCopy,'Name');
                targetDisplayNameClean = strrep(targetDisplayName, newline, ' ');
            catch ME_getname
                 fprintf('!! FOUT: Kon nie naam kry vir teiken %s nie: %s. Slaan oor.\n', currentTargetPath, ME_getname.message);
                 skippedCount = skippedCount + 1; fprintf('---\n'); 
                 continue;
            end

            fprintf('Verwerk Teiken: %s (%d/%d)\n', currentTargetPath, i, numTargets); % Wys oorspronklike pad
            relevantBlockPathsInCopy = {}; % Stoor paaie van blokke in kopie wat hierdie keer ont-kommentarieër word
            imageFileName = '';

            % --- Stap 1: Vind en Ont-kommentarieër Relevante Blokke (in Kopie) ---
            fprintf('  Ont-kommentarieër blokke onder %s (in Kopie)...\n', targetDisplayNameClean);
            relevantCount = 0;
            for k = 1:length(allGeoBlockPaths_InCopy) % Loop deur lys wat ons reeds het
                blockPathInCopy = allGeoBlockPaths_InCopy{k};
                % Kyk of blokpad (in kopie) onder huidige teikenpad (in kopie) val
                if startsWith(blockPathInCopy, [currentTargetPathInCopy '/']) || strcmp(blockPathInCopy, currentTargetPathInCopy)
                    % Maak seker dit was een van dié wat ons aanvanklik uitgekommentarieër het
                    if isKey(originalCommentStates_InCopy, blockPathInCopy)
                         set_param(blockPathInCopy, 'Commented', 'off'); % Werk op kopie
                         relevantBlockPathsInCopy{end+1} = blockPathInCopy; %#ok<AGROW>
                         relevantCount = relevantCount + 1;
                    end
                end
            end
            fprintf('  %d relevante blok(ke) in kopie ont-kommentarieër.\n', relevantCount);
            if relevantCount == 0 && ~isRootTarget, fprintf('  Geen meetkunde blokke hier nie. Slaan oor.\n'); skippedCount = skippedCount + 1; fprintf('---\n'); 
                continue;
            elseif isRootTarget && relevantCount == 0, fprintf('  Nota: Modelwortel het geen direkte meetkundeblokke gevind nie, gaan voort...\n'); 
            end

             % --- Stap 1b: Bepaal Uitset Lêernaam (Gebaseer op OORSPRONKLIKE pad) ---
             fprintf('  Bepaal lêernaam gebaseer op oorspronklike volle pad...\n');
             outputNameBase = strrep(currentTargetPath, '/', '_'); % Gebruik oorspronklike pad
             outputNameBase = matlab.lang.makeValidName(outputNameBase);
             maxLen = config.maxFilenameLength; % Kry vanaf oorspronklike config
             if length(outputNameBase) > maxLen, fprintf('  Waarskuwing: Pad-gebaseerde lêernaambasis te lank (%d kar), kort af na %d.\n', length(outputNameBase), maxLen); outputNameBase = outputNameBase(1:maxLen); 
             end
             if isempty(outputNameBase), outputNameBase = ['UnnamedPath' num2str(i)]; 
             end
             fprintf('  Gegenereerde lêernaambasis: %s\n', outputNameBase);
             

            % --- Stap 2a: Bepaal Dinamiese Venster Grootte ---
            targetWinW = config.captureSettings.defaultWindowSize(1); targetWinH = config.captureSettings.defaultWindowSize(2);
            if config.useDynamicWindowSize
                try
                    blockSizePos = get_param(currentTargetPathInCopy, 'Position'); blockW = blockSizePos(3) - blockSizePos(1); blockH = blockSizePos(4) - blockSizePos(2);
                    if blockH > 0
                        blockAspectRatio = blockW / blockH; fprintf('  Blok %s aspekverhouding: %.3f (W:%d, H:%d)\n', targetDisplayNameClean, blockAspectRatio, blockW, blockH);
                        tempW = config.captureSettings.maxWindowSize(1); 
                        % Start - Modified Aspect ratio determination
                        tempH = tempW / blockAspectRatio;
                        if tempH < config.captureSettings.minWindowSize(2) || tempH > config.captureSettings.maxWindowSize(2) 
                           tempH = config.captureSettings.maxWindowSize(2); 
                           tempW = tempH * blockAspectRatio;
                           if tempW < config.captureSettings.minWindowSize(1) || tempW > config.captureSettings.maxWindowSize(1)
                               tempW = config.captureSettings.defaultWindowSize(1); 
                               tempH = tempW / blockAspectRatio;
                               if tempH < config.captureSettings.minWindowSize(2) || tempH > config.captureSettings.maxWindowSize(2) 
                                   tempH = config.captureSettings.defaultWindowSize(2); 
                                   tempW = tempH * blockAspectRatio;
                               end
                           end
                        end
                        
                        targetWinW = tempW+(50*config.screenScale); 
                        targetWinH = tempH+((152+75)*config.screenScale); 
                        targetWinW = round(targetWinW); 
                        targetWinH = round(targetWinH);
                        % End - Modified Aspect ratio determination
                        fprintf('  Teiken ME Venster Grootte (bereken & beperk): %d x %d\n', targetWinW, targetWinH);
                    else fprintf('  Waarskuwing: Blok hoogte is nul, gebruik verstek venstergrootte.\n'); 
                    end
                catch ME_size, fprintf('  Waarskuwing: Kon nie blokgrootte kry/bereken nie: %s. Gebruik verstek.\n', ME_size.message); 
                end
            else fprintf('  Gebruik verstek venstergrootte: %d x %d\n', targetWinW, targetWinH); 
            end

            % --- Stap 2b: Dateer KOPIE op & Beheer ME ---
            fprintf('  Dateer kopie op vir ME...\n');
            set_param(tempModelName, 'SimulationCommand', 'update'); pause(1.0); % Update kopie
            fprintf('  Bring ME na vore (wys kopie) en stel grootte...\n');
            % na 2025 is die venster ander genoem
            explorerTitle = ['Multibody Explorer - ', tempModelName]; % Titel wys kopie naam
            %
            msgBring = bringWindowToFrontPS(explorerTitle); disp(msgBring); pause(0.5);
            % currentConfig
            newLeft = config.captureSettings.windowPos(1); newTop = config.captureSettings.windowPos(2);
            statusMsg = setWindowPosSizePS(explorerTitle, newLeft, newTop, targetWinW, targetWinH); disp(statusMsg); pause(0.5);
            fprintf('  Stel ME aansig (Fit to View)...\n');
            % For the new ME spacebar fits to view
            msgEnter = sendKeystrokesPS_SendKeys(' ', 100); disp(msgEnter); pause(1.0);

            % --- Stap 3: Bereken ROI & Neem Skermknip ---
             fprintf('  Bereken ROI en neem skermknip...\n');
             try
                 roi_left = newLeft + 40; 
                 roi_top = newTop + 152; 
                 roi_width = targetWinW -40-10; 
                 roi_height = targetWinH - 152 - 75; 

                 captureRoi = round([roi_left, roi_top, roi_width, roi_height]*config.screenScale);
                 if any(captureRoi(3:4) <= 0), error('Berekende ROI breedte/hoogte is nul of negatief.'); 
                 end
                 fprintf('  Berekende ROI (volgens formule): [L:%d, T:%d, W:%d, H:%d]\n', captureRoi);
                 [img, msgCap] = captureScreenWinPS(captureRoi);
                 if ~isempty(img)
                     imageFileName = fullfile(config.outputDirBase, [outputNameBase '.' config.imageFormat]); % Gebruik pad-gebaseerde naam
                     imwrite(img, imageFileName); fprintf('  ME Beeld gestoor na: %s\n', imageFileName);
                     if relevantCount > 0 || isRootTarget, processedCount = processedCount + 1; 
                     else skippedCount = skippedCount + 1; 
                     end
                     % Stoor inligting vir latere masker opdatering
                     if ~isempty(imageFileName) && config.updateMaskImage && ~isRootTarget
                         maskUpdatesToDo{end+1} = {currentTargetPath, imageFileName}; %#ok<AGROW>
                     end
                 else fprintf('  !! FOUT met neem van skermknip: %s\n', msgCap); skippedCount = skippedCount + 1; 
                 end
             catch ME_roi_capture, fprintf('  !! FOUT met ROI/knip: %s\n', ME_roi_capture.message); skippedCount = skippedCount + 1; 
             end

            % --- Stap 4: Her-kommentarieër Relevante Blokke (in Kopie) ---
            fprintf('  Her-kommentarieër %d blok(ke) in kopie...\n', length(relevantBlockPathsInCopy));
             for k = 1:length(relevantBlockPathsInCopy)
                 blockPathInCopy = relevantBlockPathsInCopy{k};
                 try set_param(blockPathInCopy, 'Commented', 'on'); % Kommentarieër weer uit
                 catch ME_recomment, fprintf('  Waarskuwing: Kon nie blok %s her-kommentarieër nie: %s\n', blockPathInCopy, ME_recomment.message); 
                 end
             end

            % Stap 5: Masker opdatering word uitgestel

             fprintf('---\n'); % Skuif skeier na einde van suksesvolle try blok

        catch ME_LoopBody % Vang fout binne die lus
            fprintf('\n!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!\n');
            fprintf('!! FOUT binne hooflus vir teiken: %s\n', currentTargetPath);
            fprintf('!! Foutboodskap: %s\n', ME_LoopBody.message);
            fprintf('!! Fout Identifiseerder: %s\n', ME_LoopBody.identifier);
            fprintf('   Stack:\n');
            for k_stack = 1:length(ME_LoopBody.stack)
                fprintf('     File: %s, Name: %s, Line: %d\n', ME_LoopBody.stack(k_stack).file, ME_LoopBody.stack(k_stack).name, ME_LoopBody.stack(k_stack).line);
            end
            fprintf('!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!\n');
            skippedCount = skippedCount + 1; % Tel as oorgeslaan
             % Probeer steeds om relevante blokke in kopie terug te kommentarieër
             fprintf('   Probeer om relevante blokke (%d) in kopie terug te kommentarieër (na fout)...\n', length(relevantBlockPathsInCopy));
             for k_err = 1:length(relevantBlockPathsInCopy) 
                 try set_param(relevantBlockPathsInCopy{k_err}, 'Commented', 'on'); 
                 catch 
                 end 
             end
             fprintf('---\n'); % Skeier na fout hantering
             % Laat die lus voortgaan na die volgende iterasie
        end % EINDE Groot try-catch om die lus

    end % Einde for-lus deur substelsels

    totalTime = toc(startTime);

    % --- Maak Kopie Toe en Verwyder Dit (word deur cleanupObj hanteer) ---
    % Ons hoef niks hier te doen nie, die onCleanup objek doen die werk.
    fprintf('\n--- Tydelike kopie sal nou outomaties skoongemaak word ---\n');


    % --- Pas Masker Opdaterings toe op OORSPRONKLIKE Model ---
    fprintf('\n--- Pas Masker Opdaterings Toe op Oorspronklike Model (%s) ---\n', baseModelName);
    if config.updateMaskImage && ~isempty(maskUpdatesToDo)
        % Maak seker oorspronklike model is gelaai
        if isempty(find_system('SearchDepth', 0, 'Name', baseModelName))
            fprintf('  Laai oorspronklike model weer: %s...\n', baseModelName); load_system(baseModelName);
        end
        numMaskUpdates = length(maskUpdatesToDo);
        fprintf('  Voer %d masker opdatering(s) uit...\n', numMaskUpdates);
        for idx = 1:numMaskUpdates
            maskInfo = maskUpdatesToDo{idx};
            targetPathOrig = maskInfo{1}; imageFileNameForMask = maskInfo{2};
            try targetDisplayNameOrig = get_param(targetPathOrig, 'Name'); 
            catch, targetDisplayNameOrig = targetPathOrig; 
            end % Probeer naam kry
             fprintf('  Dateer masker op vir %s...\n', targetDisplayNameOrig);
             try
                 [~, imgNameOnly, imgExtOnly] = fileparts(imageFileNameForMask); imagePathForCmd = [imgNameOnly, imgExtOnly];
                 if ~config.maskImageUseRelativePath, absPath = which(imageFileNameForMask); 
                     if isempty(absPath), absPath = fullfile(pwd, imageFileNameForMask); 
                     end; imagePathForCmd = strrep(absPath, '\', '\\'); fprintf('    Gebruik absolute pad: %s\n', imagePathForCmd);
                 else fprintf('    Gebruik relatiewe pad: %s\n', imagePathForCmd); 
                 end
                 ports = get_param(targetPathOrig, 'Ports'); portCmds = {};
                 for p_in = 1:ports(1), portCmds{end+1} = sprintf('port_label(''input'', %d, ''In%d'');', p_in, p_in); 
                 end 
                 for p_out = 1:ports(2), portCmds{end+1} = sprintf('port_label(''output'', %d, ''Out%d'');', p_out, p_out); 
                 end
                 mainImageCmd = sprintf('image(''%s'');', imagePathForCmd); % Sonder ',center'
                 maskCmd = sprintf('%s\n%s', mainImageCmd, strjoin(portCmds, '\n'));
                 fprintf('    Masker Opdrag: %s\n', maskCmd);
                 set_param(targetPathOrig, 'MaskDisplay', maskCmd); set_param(targetPathOrig, 'MaskIconOpaque', 'opaque-with-ports');
                 fprintf('    Masker suksesvol opgedateer.\n'); modelNeedsSaving = true;
             catch ME_mask_apply, fprintf('  !! WAARSKUWING: Kon nie masker opdateer vir %s nie: %s\n', targetDisplayNameOrig, ME_mask_apply.message); 
             end
        end
    elseif ~config.updateMaskImage, fprintf('  Masker opdatering oorgeslaan (gedeaktiveer in config).\n');
    else fprintf('  Geen masker opdaterings om uit te voer nie.\n'); 
    end


    % --- Stoor OORSPRONKLIKE Model Outomaties ---
    if modelNeedsSaving && config.autoSaveModel % Gebruik oorspronklike config
        fprintf('\n--- Stoor Oorspronklike Model Outomaties ---\n');
        try set_param(baseModelName, 'Dirty', 'off'); save_system(baseModelName); fprintf('Model "%s" suksesvol gestoor.\n', baseModelName);
        catch ME_save, fprintf('** WAARSKUWING: Outo-stoor het gefaal: %s\n** Stoor asb handmatig.**\n', ME_save.message); 
        end
    elseif modelNeedsSaving && ~config.autoSaveModel
         fprintf('\n******************************************************\n');
         fprintf('*** Model masker ikone is opgedateer.              ***\n');
         fprintf('*** Outo-stoor is gedeaktiveer. STOOR asb die model (%s). ***\n', baseModelName);
         fprintf('******************************************************\n');
    elseif ~modelNeedsSaving, fprintf('\nOorspronklike model is nie gewysig nie, geen stooraksie nodig.\n'); 
    end

    fprintf('ME Skermknip proses voltooi.\n');

% Hier sal die cleanupObj outomaties sy funksie roep omdat executeExportME nou eindig

end % EINDE FUNKSIE executeExportME


% --- Helper funksie vir skoonmaak ---
function cleanupCopy(tempModelName)
    fprintf('\n--- Begin Skoonmaak: Verwyder Tydelike Kopie --- \n');
    try
        % Maak model toe as dit nog oop is
        if ~isempty(find_system('SearchDepth', 0, 'Name', tempModelName))
            close_system(tempModelName, 0); % Stoor geen veranderinge aan kopie nie
            fprintf('  Model kopie "%s" toegemaak.\n', tempModelName);
        else
             fprintf('  Model kopie "%s" was reeds toe.\n', tempModelName);
        end
         % Vee lêer uit as dit bestaan
         if exist([tempModelName '.slx'], 'file')
             delete([tempModelName '.slx']);
             fprintf('  Model kopie lêer "%s.slx" suksesvol verwyder.\n', tempModelName);
         else
              fprintf('  Model kopie lêer "%s.slx" nie gevind om uit te vee nie.\n', tempModelName);
         end
    catch ME_cleanup
        warning('Fout tydens skoonmaak van model kopie "%s": %s', tempModelName, ME_cleanup.message);
    end
     fprintf('--- Skoonmaak Voltooi --- \n');
end