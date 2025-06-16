% Main script to configure and run the RECURSIVE geometry image export process.
% Generates one image per subsystem containing all solids underneath it.
% Filenames are based on concatenated geometry file names.
% Includes options for mask updates, auto-saving, and keeping figures open.

    % --- Configuration ---
    config = struct();
    config.modelName = 'SSVT_FSAE_simplified';
    config.outputDirBase = 'Images_SSVT_FSAE_Simplfied'; % Updated dir name
    config.imageFormat = 'png';

    % Processing Options
    config.updateMaskImage = true;          % SET TO true TO ATTEMPT MASK UPDATES
    config.overwriteMaskDisplay = true;    % SET TO true to overwrite existing mask commands, false to skip non-empty masks
    config.maskImageUseRelativePath = true; % SET TO true to use only filename in mask (requires image dir on path)
    % Saving and Figure Handling
    config.autoSaveModel = true;            % SET TO true to auto-save model if masks were changed
    config.keepFiguresOpen = false;         % SET TO true to leave generated figures open

    % View Configuration
    config.generateMultiView = false;
    config.showTitle = false; % Note: Title content in plotAndSave might need adjustment if based on subsystem name
    config.showSingleViewAxis = false;
    config.singleViewSetting = [135, 30];

    % Dynamic Figure Size Configuration
    config.useDynamicFigureSize = true;
    config.minFigureSize = 1000;
    config.maxFigureSize = 3000;
    config.defaultFigureWidth = 1500;
    config.defaultFigureHeight = 1500;

    % Advanced Configuration
    % config.meshMaxEdgeLength = Inf; % <<< REMOVED: No longer needed as STEP/PDE support is removed
    config.orthoViewPadding = 1.1;
    config.tiledLayoutPadding = 'compact';
    config.tiledLayoutSpacing = 'compact';
    config.exportResolution = 300;
    config.maxFilenameLength = 150; % Max characters for concatenated part of filename

    % --- Run the export process ---
    [processedCount, skippedCount, totalTime,allVertices, allFaces, allColors, allOpacities] = executeExport(config);
    addpath(genpath(pwd))
    % --- Display Summary ---
    fprintf('\n==================== SUMMARY ====================\n');
    fprintf('Finished RECURSIVE Geometry image generation for model: %s\n', config.modelName);
    fprintf('Output directory base: %s\n', config.outputDirBase);
    fprintf('Processed %d Subsystems (containing solids), Skipped/Empty %d Subsystems.\n', processedCount, skippedCount);
    fprintf('Total time: %.2f seconds (%.2f min).\n', totalTime, totalTime/60);
    fprintf('===============================================\n');

    % Optional: Open the output directory
    outputDirFinal = fullfile(config.outputDirBase, iff(config.generateMultiView, '_MultiView', '_SingleView'));
    fprintf('Output generated in: %s\n', outputDirFinal);
    % ... (open commands) ...