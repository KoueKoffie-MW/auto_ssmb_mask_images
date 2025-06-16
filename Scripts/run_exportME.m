% Hoofskrip om die ME-gebaseerde beeldgenerering te konfigureer en te roep.

    clear config; % Maak seker ou config is weg
    config = struct();

    % Model & Uitset
    config.modelName = 'Makhlulu_05_mask_images_new'; % Jou model
    % config.modelName = 'andermodel'; % Jou model
    config.outputDirBase = 'Images_ME_MAKHLULU2'; % Uitsetgids basis
    mkdir(config.outputDirBase)
    config.imageFormat = 'png';       % Beeldformaat
    config.screenScale = 1.5; % Skerm skaal soos gestel in die rekenaar settings vir die skerm waar die ME oopmaak
    config.MATLAB2025plus = true; % Stel of dit in 'n weergawe na 2025a is (true) of nie (false)

    % Masker Opdatering
    config.updateMaskImage = true;          % Stel na true om maskers te probeer opdateer
    config.overwriteMaskDisplay = true;    % Stel na true om bestaande maskers oor te skryf
    config.maskImageUseRelativePath = true; % Gebruik relatiewe pad in masker opdrag

    % Venster & Knip Konfigurasie
    config.captureSettings = struct();
    config.useDynamicWindowSize = true; % Aktiveer dinamiese grootte
    config.captureSettings.minWindowSize = [200, 200]; % Minimum venster grootte [B, H]
    config.captureSettings.maxWindowSize = [1280, 780];% Maksimum venster grootte [B, H]
    config.captureSettings.defaultWindowSize = [1280, 780]; % Standaard venster grootte [B, H]
    config.captureSettings.windowPos = [1, 1]; % Posisie (X,Y) links bo_exportME leer
    

    % Lêernaam Konfigurasie
    % <<< NUUT BYGEVOEG >>>
    config.maxFilenameLength = 150; % Maksimum karakters vir saamgestelde deel van lêernaam
    % <<< EINDE NUUT >>>

    % Stoor & Ander
    config.autoSaveModel = false; % Stel versigtig hiermee weens kommentaar aan/af

    % --- Roep die ME uitvoer proses ---
    if config.MATLAB2025plus
        [processedCount, skippedCount, totalTime] =  executeExportME25p(config);
    else
        [processedCount, skippedCount, totalTime] = executeExportME(config);
    end
     addpath(genpath(pwd))
    % --- Wys Opsomming ---
    fprintf('\n==================== OPSOMMING (ME Metode) ====================\n');
    fprintf('Voltooi ME beeldgenerering vir model: %s\n', config.modelName);
    fprintf('Uitsetgids basis: %s\n', config.outputDirBase);
    fprintf('%d Substelsels verwerk (beelde geneem), %d Substelsels oorgeslaan/leeg.\n', processedCount, skippedCount);
    fprintf('Totale tyd: %.2f sekondes (%.2f min).\n', totalTime, totalTime/60);
    fprintf('===============================================================\n');

    % Opsioneel: Maak die uitsetgids oop
    outputDirFinal = fullfile(config.outputDirBase, '_ME_Images');
    fprintf('Beelde gegenereer in: %s\n', outputDirFinal);
    %winopen(outputDirFinal); % Vir Windows
