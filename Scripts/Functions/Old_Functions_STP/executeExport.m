function [processedCount, skippedCount, totalTime] = executeExport(config)
% Orchestrates the RECURSIVE geometry export process.
% Finds subsystems, finds solids underneath, aggregates, plots, prints,
% updates masks (optional), and auto-saves (optional).
% Filenames based on aggregated geometry names.

    startTime = tic;
    processedCount = 0;
    skippedCount = 0; % Counts subsystems skipped or found empty/failed
    modelNeedsSaving = false; % Flag to track if model was modified

    % --- Determine Output Directory ---
    if config.generateMultiView
        fprintf('Starting Multi-View Geometry image generation (Recursive) for model: %s\n', config.modelName);
        outputDir = fullfile(config.outputDirBase, '_MultiView');
    else
        fprintf('Starting Single-View Geometry image generation (Recursive) for model: %s\n', config.modelName);
        outputDir = fullfile(config.outputDirBase, '_SingleView');
    end
    currentConfig = config; % Copy config
    currentConfig.outputDir = outputDir;

    % --- Initialization ---
    fprintf('\n--- Initialization ---\n');
    try
        hasPdeToolbox = license('test', 'PDE_Toolbox');
        if hasPdeToolbox, fprintf('PDE Toolbox found.\n'); else fprintf('PDE Toolbox not found. STEP/STP files will be skipped.\n'); end
        currentConfig.hasPdeToolbox = hasPdeToolbox;
        modelIsLoaded = ~isempty(find_system('SearchDepth', 0, 'Name', currentConfig.modelName));
        if ~modelIsLoaded, load_system(currentConfig.modelName);
            fprintf('Model "%s" loaded.\n', currentConfig.modelName);
        else fprintf('Model "%s" already loaded.\n', currentConfig.modelName);
        end
        if ~exist(currentConfig.outputDir, 'dir'), mkdir(currentConfig.outputDir); fprintf('Created output directory: %s\n', currentConfig.outputDir);
        end
    catch ME_init
        error('Initialization failed: %s', ME_init.message);
    end

    % --- Find Target Subsystems (Including Model Root) ---
    fprintf('\n--- Finding Target Subsystems ---\n');
    modelRoot = bdroot(currentConfig.modelName);
    subsystemPaths = find_system(modelRoot, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'BlockType', 'SubSystem');
    targetPaths = [{modelRoot}; subsystemPaths];
    fprintf('Found %d subsystems to check (plus model root).\n', length(subsystemPaths));

    % --- Process Each Target Subsystem ---
    fprintf('\n--- Processing Target Subsystems ---\n');
    numTargets = length(targetPaths);
    allFigHandles = [];

    for i = 1:numTargets
        currentTargetPath = targetPaths{i};
        isRootTarget = strcmp(currentTargetPath, modelRoot);
        targetDisplayName = get_param(currentTargetPath,'Name');
        targetDisplayNameClean = strrep(targetDisplayName, newline, ' ');

        fprintf('Checking Target: %s (%d/%d)\n', targetDisplayNameClean, i, numTargets);
        figHandle = [];

        try
            % Find solids underneath
            solidBlocksUnder = find_system(currentTargetPath, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'SearchDepth', Inf, 'ReferenceBlock', sprintf('sm_lib/Body Elements/File Solid'));
            if isempty(solidBlocksUnder)
                fprintf('  No File Solid blocks found under this target. Skipping.\n');
                skippedCount = skippedCount + 1; fprintf('---\n'); continue;
            end

            fprintf('  Found %d File Solid block(s) under %s. Aggregating...\n', length(solidBlocksUnder), targetDisplayNameClean);
            % Aggregate geometry data AND geometry base names AND opacity
            allVertices = {}; allFaces = {}; allColors = {}; allOpacities = {};
            geometryBaseNames = {};
            loadedAtLeastOne = false;
            for j = 1:length(solidBlocksUnder)
                blockPath = solidBlocksUnder{j};
                 % Call loadBlockGeometry (which now uses GraphicOpacity)
                [vertices, faces, blockColor, blockOpacity, fileInfo, loadStatus] = loadBlockGeometry(blockPath, currentConfig);
                if loadStatus && validateGeometry(vertices, faces)
                     allVertices{end+1} = vertices;
                     allFaces{end+1} = faces;
                     allColors{end+1} = blockColor; %#ok<AGROW>
                     allOpacities{end+1} = blockOpacity; %#ok<AGROW> % Store opacity
                     geometryBaseNames{end+1} = fileInfo.baseName; %#ok<AGROW> % Store base name
                     loadedAtLeastOne = true;
                 else
                     fprintf('    - Skipping invalid/failed geometry from: %s\n', get_param(blockPath,'Name'));
                 end
            end

            if ~loadedAtLeastOne
                fprintf('  Skipping target %s: No valid geometry could be loaded.\n', targetDisplayNameClean);
                skippedCount = skippedCount + 1; fprintf('---\n'); continue;
            end

            fprintf('  %d valid geometries aggregated for target %s.\n', length(allVertices), targetDisplayNameClean);
            % --- *** Determine Output Filename Base from Geometry Names *** ---
            uniqueNames = unique(geometryBaseNames);
            outputNameBase = strjoin(uniqueNames, '_'); % Join unique names with underscore
            % Limit length
            maxLen = currentConfig.maxFilenameLength;
            if length(outputNameBase) > maxLen
                fprintf('  Warn: Concatenated filename base too long (%d chars), truncating to %d.\n', length(outputNameBase), maxLen);
                outputNameBase = [outputNameBase(1:maxLen) '_etc'];
            end
            % Ensure valid filename
            outputNameBase = matlab.lang.makeValidName(outputNameBase);
            if isempty(outputNameBase), outputNameBase = 'UnnamedGroup'; end % Fallback if names were empty/invalid
            fprintf('  Generated filename base: %s\n', outputNameBase);
            % --- *** End Filename Determination *** ---


            % --- Plotting and Saving ---
            [targetW, targetH] = calculateTargetSize(currentTargetPath, currentConfig);
            fprintf('  Target image size (pixels): [%d x %d] @ %d DPI (based on %s)\n', targetW, targetH, currentConfig.exportResolution, targetDisplayNameClean);
            % Pass allOpacities to plotAndSaveGroupGeometry
            [figHandle, printStatus, savedImageFileName] = plotAndSaveGroupGeometry(allVertices, allFaces, allColors, allOpacities, targetW, targetH, outputNameBase, currentTargetPath, currentConfig); % outputNameBase here hasn't got _4V yet
            if ~isempty(figHandle) && currentConfig.keepFiguresOpen
                allFigHandles = [allFigHandles, figHandle];
            end

            % --- Update Mask if Save Succeeded and Configured ---
            if printStatus
                processedCount = processedCount + 1;
                if currentConfig.updateMaskImage && ~isRootTarget && ~isempty(savedImageFileName)
                    try
                        proceedWithUpdate = true;
                        if ~currentConfig.overwriteMaskDisplay
                            currentMaskDisplay = get_param(currentTargetPath, 'MaskDisplay');
                            maskIconOpaque = get_param(currentTargetPath,'MaskIconOpaque'); % Check existing setting
                            if ~isempty(strtrim(currentMaskDisplay)) || ~isempty(strtrim(maskIconOpaque))
                                fprintf('  Skipping MaskDisplay/MaskIconOpaque update for %s (already has content and overwrite disabled).\n', targetDisplayNameClean);
                                proceedWithUpdate = false;
                            end
                        end

                        if proceedWithUpdate
                            % Determine image path/name for mask command
                            [~, imgName, imgExt] = fileparts(savedImageFileName); % savedImageFileName includes _4V if multi-view
                            imageNameExt = [imgName, imgExt]; % e.g., 'base_4V.png' or 'base.png'

                            % Determine ALTERNATIVE image name
                            alternativeImageNameExt = '';
                            suffix = '_4V';
                            if config.generateMultiView % Current is multi-view (_4V)
                                if endsWith(imgName, suffix)
                                    altImgName = imgName(1:end-length(suffix));
                                    alternativeImageNameExt = [altImgName, imgExt]; % e.g., 'base.png'
                                end
                            else % Current is single-view (no suffix)
                                altImgName = [imgName, suffix];
                                alternativeImageNameExt = [altImgName, imgExt]; % e.g., 'base_4V.png'
                            end

                            % Construct path for the CURRENT image
                            imagePathForCmd = imageNameExt; % Default to relative
                            if ~currentConfig.maskImageUseRelativePath
                                absPath = which(savedImageFileName);
                                if isempty(absPath), absPath = fullfile(pwd, savedImageFileName); end
                                if exist(absPath, 'file') ~= 2, error('Current image path could not be determined for mask update.'); end
                                imagePathForCmd = strrep(absPath, '\', '\\');
                                fprintf('  Using absolute path for mask: %s\n', imagePathForCmd);
                            else
                                fprintf('  Using relative path (filename only) for mask: %s\n', imageNameExt);
                                fprintf('    (Ensure directory containing images is on MATLAB path when viewing mask)\n');
                            end

                            % Construct path for the ALTERNATIVE image (for comment)
                            alternativeImagePathForCmd = '';
                            if ~isempty(alternativeImageNameExt)
                                alternativeImagePathForCmd = alternativeImageNameExt; % Default to relative
                                if ~currentConfig.maskImageUseRelativePath
                                     % Need to construct potential absolute path for alternative
                                     altAbsPath = fullfile(fileparts(savedImageFileName), alternativeImageNameExt);
                                     % We don't strictly need to check existence for the comment path
                                     alternativeImagePathForCmd = strrep(altAbsPath, '\', '\\');
                                end
                            end

                            % *** Construct MaskDisplay command WITH PORTS and COMMENT ***
                            ports = get_param(currentTargetPath, 'Ports');
                            portCmds = {};
                            for p_in = 1:ports(1), portCmds{end+1} = sprintf('port_label(''input'', %d, ''In%d'');', p_in, p_in); end
                            for p_out = 1:ports(2), portCmds{end+1} = sprintf('port_label(''output'', %d, ''Out%d'');', p_out, p_out); end

                            % Construct the main image command
                            mainImageCmd = sprintf('image(''%s'', ''center'');', imagePathForCmd);

                            % Construct the comment command (if alternative exists)
                            commentCmd = '';
                            if ~isempty(alternativeImagePathForCmd)
                                commentCmd = sprintf('\n%% image(''%s'', ''center''); %% Alternative view', alternativeImagePathForCmd);
                            end

                             % Combine commands
                            maskCmd = sprintf('%s\n%s%s', mainImageCmd, strjoin(portCmds, '\n'), commentCmd);

                            fprintf('  Attempting to set MaskDisplay for: %s\n', currentTargetPath);
                            fprintf('  Mask Command:\n%s\n', maskCmd);
                            set_param(currentTargetPath, 'MaskDisplay', maskCmd);

                            % <<< CORRECTED: Set MaskIconOpaque to 'opaque-with-ports' >>>
                            try
                                fprintf('  Attempting to set MaskIconOpaque to ''opaque-with-ports'' for: %s\n', currentTargetPath);
                                set_param(currentTargetPath, 'MaskIconOpaque', 'opaque-with-ports'); % Correct parameter name and value
                                fprintf('  Successfully set MaskIconOpaque for %s.\n', targetDisplayNameClean);
                            catch ME_maskicon
                                fprintf('  ** WARNING: Could not set MaskIconOpaque for %s. Error: %s\n', targetDisplayNameClean, ME_maskicon.message);
                                fprintf('     (You may need to set "Icon transparency" manually in Mask Editor -> Icon tab)\n');
                            end
                            % <<< End Set MaskIconOpaque >>>

                            fprintf('  Successfully updated mask for %s.\n', targetDisplayNameClean);
                            modelNeedsSaving = true; % Mark model needs saving
                        end % end if proceedWithUpdate

                    catch ME_mask
                        fprintf('  ** WARNING: Could not update mask for %s. Error: %s\n', targetDisplayNameClean, ME_mask.message);
                    end
                % (Rest of skipping conditions remain the same)
                elseif ~currentConfig.updateMaskImage, fprintf('  Skipping Mask update (disabled by config).\n');
                elseif isRootTarget, fprintf('  Skipping Mask update for model root.\n');
                elseif isempty(savedImageFileName), fprintf('  Skipping Mask update because image filename was not returned.\n');
                end % End Mask Update Logic
            else
                skippedCount = skippedCount + 1; % Count as skipped if save failed
            end % End if printStatus

        catch ME_target
            fprintf('!! ERROR processing target %s: %s\n', currentTargetPath, ME_target.message);
            fprintf('   Stack trace:\n'); for k=1:length(ME_target.stack), fprintf('     File: %s, Name: %s, Line: %d\n', ME_target.stack(k).file, ME_target.stack(k).name, ME_target.stack(k).line); end
            skippedCount = skippedCount + 1;
            if ~isempty(figHandle) && isgraphics(figHandle), close(figHandle); end
        end
        fprintf('---\n'); % Separator
    end % End for loop through target subsystems

    totalTime = toc(startTime);
    % --- Auto-Save Model ---
    if modelNeedsSaving && currentConfig.autoSaveModel
        fprintf('\n--- Auto-saving Model ---\n');
        try
            save_system(currentConfig.modelName);
            fprintf('Model "%s" saved successfully.\n', currentConfig.modelName);
        catch ME_save
            fprintf('** WARNING: Auto-save failed for model "%s". Error: %s\n', currentConfig.modelName, ME_save.message);
            fprintf('** Please save the model manually to keep mask changes. **\n');
        end
    elseif modelNeedsSaving && ~currentConfig.autoSaveModel
         fprintf('\n******************************************************\n');
         fprintf('*** Model mask icons have been updated.            ***\n');
         fprintf('*** Auto-save disabled. Please SAVE the model (%s). ***\n', config.modelName);
         fprintf('******************************************************\n');
    end

    fprintf('Export process finished.\n');
end % END FUNCTION executeExport