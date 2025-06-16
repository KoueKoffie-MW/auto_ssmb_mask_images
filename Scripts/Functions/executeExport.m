function [processedCount, skippedCount, totalTime,allVertices, allFaces, allColors, allOpacities] = executeExport(config)
% Orchestrates the RECURSIVE geometry export process (STL PLOTTING).
% WORKS ON A COPY OF THE MODEL for safety.
% Saves images into view-specific subdirectories for single-view mode.
% Filenames based on SUBSYSTEM NAME + HANDLE for uniqueness.
% Tries to set mask parameters ('imageBaseName', 'availableViews', 'ViewSelection')
% to enable interactive view selection via the mask.

    startTime = tic;
    processedCount = 0;
    skippedCount = 0;
    modelNeedsSaving = false; % For the original model's mask updates

    baseModelName = config.modelName; % Store original name
    tempModelName = [baseModelName '_TempCopyForPlot']; % Temp name for this workflow
    % Store {targetPathOrig, imageBaseName, viewSubDirList, defaultViewSubDir}
    maskUpdatesToDo = {};
    cleanupObj = []; % Initialize cleanup object handle

    try % <<< Main TRY block for the entire process >>>

        % --- Determine BASE Output Directory ---
        if config.generateMultiView
            baseOutputDir = fullfile(config.outputDirBase, '_MultiView');
            fprintf('Starting Multi-View image generation. Base output: %s\n', baseOutputDir);
        else
            baseOutputDir = fullfile(config.outputDirBase, '_SingleView');
            fprintf('Starting Single-View image generation. Base output: %s\n', baseOutputDir);
        end
        if ~exist(baseOutputDir, 'dir'), mkdir(baseOutputDir); end

        % --- Create and Load Model Copy ---
        fprintf('\n--- Creating Temporary Model Copy for Plotting ---\n');
        try
            if isempty(find_system('SearchDepth', 0, 'Name', baseModelName)), fprintf('  Loading original model: %s...\n', baseModelName); load_system(baseModelName); end
            if exist([tempModelName '.slx'], 'file'), fprintf('  Deleting existing old copy: %s.slx\n', tempModelName); delete([tempModelName '.slx']); end
            if ~isempty(find_system('SearchDepth', 0, 'Name', tempModelName)), fprintf('  Closing existing old copy...\n'); close_system(tempModelName, 0); end
            fprintf('  Saving copy as: %s...\n', tempModelName); save_system(baseModelName, tempModelName);
            fprintf('  Loading copy: %s...\n', tempModelName); load_system(tempModelName);
            fprintf('  Now working on copy: %s\n', tempModelName);
        catch ME_copy, error('Could not create or load temporary model copy: %s', ME_copy.message); end

        % --- Set up automatic cleanup for the copy ---
        cleanupObj = onCleanup(@() cleanupCopyPlotting(tempModelName));

        % --- Initialization ---
        fprintf('\n--- Initialization ---\n');
        if isempty(find_system('SearchDepth', 0, 'Name', tempModelName)), error('Temporary model copy "%s" is unexpectedly not loaded.', tempModelName); end
        screenSize = get(0, 'ScreenSize'); screenW = screenSize(3); screenH = screenSize(4); fprintf('Screen size detected: %d x %d\n', screenW, screenH);

        % --- Find Target Subsystems (in Copy) ---
        fprintf('\n--- Finding Target Subsystems (in Copy) ---\n'); targetPaths_InCopy = {};
        try modelRootInCopy = bdroot(tempModelName); subsystemPathsInCopy = find_system(modelRootInCopy, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'BlockType', 'SubSystem'); targetPaths_InCopy = [{modelRootInCopy}; subsystemPathsInCopy]; fprintf('  Found %d subsystems (plus root) in copy.\n', length(subsystemPathsInCopy)); if isempty(targetPaths_InCopy), error('No target paths found in copy.'); end
        catch ME_find_targets, error('Could not find target subsystems in copy: %s', ME_find_targets.message); end

        % --- Process Each Target Subsystem (in Copy) ---
        fprintf('\n--- Processing Target Subsystems (in Copy) ---\n'); numTargets = length(targetPaths_InCopy); allFigHandles = [];

        for i = 1:numTargets
            currentTargetPathInCopy = targetPaths_InCopy{i};
            currentTargetPathOrig = strrep(currentTargetPathInCopy, tempModelName, baseModelName);
            isRootTarget = strcmp(currentTargetPathInCopy, modelRootInCopy);
            try targetDisplayName = get_param(currentTargetPathInCopy,'Name'); targetDisplayNameClean = strrep(targetDisplayName, newline, ' '); targetHandle = get_param(currentTargetPathInCopy, 'Handle');
            catch ME_get_prop, fprintf('!! ERROR: Could not get Name/Handle for target %s: %s. Skipping.\n', currentTargetPathInCopy, ME_get_prop.message); skippedCount = skippedCount + 1; fprintf('---\n'); continue; end
            fprintf('Checking Target: %s (%s) (%d/%d)\n', targetDisplayNameClean, currentTargetPathOrig, i, numTargets);
            figHandle = [];

            try % Big try-catch for processing each target
                solidBlocksUnder = find_system(currentTargetPathInCopy, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'SearchDepth', Inf, 'ReferenceBlock', sprintf('sm_lib/Body Elements/File Solid'));
                if isempty(solidBlocksUnder) && ~isRootTarget, fprintf('  No File Solid blocks found under this target. Skipping.\n'); skippedCount = skippedCount + 1; fprintf('---\n'); continue;
                elseif isempty(solidBlocksUnder) && isRootTarget, fprintf('  No File Solid blocks found directly under model root. Processing root anyway.\n'); end

                % Aggregate geometry data
                allVertices = {}; allFaces = {}; allColors = {}; allOpacities = {}; loadedAtLeastOne = false;
                if ~isempty(solidBlocksUnder)
                    fprintf('  Found %d File Solid block(s) under %s. Aggregating...\n', length(solidBlocksUnder), targetDisplayNameClean);
                    for j = 1:length(solidBlocksUnder)
                        blockPathInCopy = solidBlocksUnder{j};
                        [vertices, faces, blockColor, blockOpacity, ~, loadStatus] = loadBlockGeometry(blockPathInCopy, config);
                        if loadStatus && validateGeometry(vertices, faces)
                             allVertices{end+1} = vertices; allFaces{end+1} = faces; allColors{end+1} = blockColor; allOpacities{end+1} = blockOpacity; loadedAtLeastOne = true; %#ok<AGROW>
                         else fprintf('    - Skipping invalid/failed/unsupported geometry from: %s\n', get_param(blockPathInCopy,'Name')); end
                    end
                end

                if ~loadedAtLeastOne && ~isRootTarget, fprintf('  Skipping target %s: No valid geometry could be loaded.\n', targetDisplayNameClean); skippedCount = skippedCount + 1; fprintf('---\n'); continue;
                elseif ~loadedAtLeastOne && isRootTarget, fprintf('  Proceeding for model root target even though no geometry was loaded/found.\n'); allVertices = {}; allFaces = {}; allColors = {}; allOpacities = {}; end
                if loadedAtLeastOne, fprintf('  %d valid geometries aggregated for target %s.\n', length(allVertices), targetDisplayNameClean); end

                % --- Determine Output Filename Base (SubsystemName_Handle from Copy) ---
                fprintf('  Determining filename base based on subsystem name + handle...\n'); outputNameBase = 'Error_NameCouldNotBeDetermined';
                try suffix = sprintf('_h%.0f', targetHandle); baseName = matlab.lang.makeValidName(targetDisplayNameClean); if isempty(baseName), baseName = 'UnnamedSubsystem'; end; maxLen = config.maxFilenameLength; maxBaseLen = maxLen - length(suffix);
                    if maxBaseLen < 1, warning('Max filename length (%d) too short for name+handle (%s). Using only handle.', maxLen, suffix); outputNameBase = matlab.lang.makeValidName(['Handle' suffix]);
                    else if length(baseName) > maxBaseLen, fprintf('  Warning: Subsystem name ''%s'' (%d chars) too long, truncating to %d chars.\n', baseName, length(baseName), maxBaseLen); baseName = baseName(1:maxBaseLen); end; outputNameBase = [baseName, suffix]; end
                    if isempty(outputNameBase), outputNameBase = ['ErrorName' num2str(i)]; end
                catch ME_name_handle, warning('Could not create name for %s (%s). Using generic name.', currentTargetPathInCopy, ME_name_handle.message); outputNameBase = ['GenericName' num2str(i)]; end
                fprintf('  Generated filename base: %s\n', outputNameBase);
                % --- End Filename Determination ---

                % --- Determine Final Output Directory and View Suffix ---
                finalOutputNameBase = outputNameBase; % Base name without view suffix
                viewSubDirName = ''; % Subdirectory name, empty for multi-view
                viewSuffix = ''; % Suffix for filename (only for multi-view now)
                finalOutputDir = baseOutputDir;
                availableViewDirs = {}; % Store list of generated views for this block
                defaultViewSubDir = ''; % Which view to set as default

                if config.generateMultiView
                    viewSuffix = '_4V';
                    finalOutputNameBase = [outputNameBase viewSuffix]; % Add suffix for multi-view filename
                    fprintf('  Multi-view: Using base output dir and suffix %s.\n', viewSuffix);
                    availableViewDirs = {'4V'}; % Only this view is generated
                    defaultViewSubDir = '4V'; % Default to the 4V image
                else % Single View: Determine subdirectory and add to list
                    viewSetting = config.singleViewSetting;
                    if isnumeric(viewSetting) && numel(viewSetting) == 2
                        az = round(viewSetting(1)); el = round(viewSetting(2));
                        viewSubDirName = sprintf('az%+d_el%+d', az, el);
                    elseif isequal(viewSetting, 3) || (ischar(viewSetting) && any(strcmpi(viewSetting,{'iso','isometric'})))
                        viewSubDirName = 'iso';
                    else
                        viewSubDirName = 'viewCustom';
                    end
                    finalOutputDir = fullfile(baseOutputDir, viewSubDirName);
                    fprintf('  Single-view: Using subdirectory: %s\n', viewSubDirName);
                    if ~exist(finalOutputDir, 'dir'), mkdir(finalOutputDir); end
                    availableViewDirs = {viewSubDirName}; % Store this view
                    defaultViewSubDir = viewSubDirName; % Default to the view generated
                end
                fprintf('  Final filename base (no view suffix): %s\n', outputNameBase);
                fprintf('  Final output directory: %s\n', finalOutputDir);
                % --- End Final Output Dir/Suffix ---

                % --- Plotting and Saving ---
                [targetW, targetH] = calculateTargetSize(currentTargetPathInCopy, config);
                fprintf('  Target image size (pixels): [%d x %d] @ %d DPI (based on %s)\n', targetW, targetH, config.exportResolution, targetDisplayNameClean);

                lenV = length(allVertices); lenF = length(allFaces); lenC = length(allColors); lenO = length(allOpacities);
                if lenV ~= lenF || lenV ~= lenC || lenV ~= lenO, fprintf('  !! ERROR: Inconsistent array lengths before plotting!\n'); fprintf('     len(Vertices): %d, len(Faces): %d, len(Colors): %d, len(Opacities): %d\n', lenV, lenF, lenC, lenO); error('Inconsistent array lengths passed to plotAndSaveGroupGeometry for target %s.', currentTargetPathOrig);
                else fprintf('  Array lengths consistent: %d elements.\n', lenV); end

                tempPlotConfig = config; tempPlotConfig.outputDir = finalOutputDir; % Tell plotter where to save
                % Pass finalOutputNameBase which INCLUDES _4V for multi-view now
                [figHandle, printStatus, savedImageFileName] = plotAndSaveGroupGeometry(allVertices, allFaces, allColors, allOpacities, targetW, targetH, finalOutputNameBase, currentTargetPathInCopy, tempPlotConfig);
                save([savedImageFileName '.mat'], 'allVertices', 'allFaces', 'allColors', 'allOpacities', '-mat');
                if ~isempty(figHandle) && config.keepFiguresOpen, allFigHandles = [allFigHandles, figHandle]; end

                % --- Store Mask Update Info (if needed) ---
                if printStatus
                     processedCount = processedCount + 1;
                    if config.updateMaskImage && ~isRootTarget && ~isempty(savedImageFileName)
                        % Store original path, BASE filename (no suffix), list of view dirs, default view dir
                        maskUpdatesToDo{end+1} = {currentTargetPathOrig, outputNameBase, availableViewDirs, defaultViewSubDir}; %#ok<AGROW>
                        fprintf('  Mask update info stored for: %s (Base Name: %s)\n', currentTargetPathOrig, outputNameBase);
                    end
                else % if printStatus was false
                     if ~isRootTarget && loadedAtLeastOne
                         fprintf('  Image saving failed for %s. Skipping.\n', targetDisplayNameClean);
                         skippedCount = skippedCount + 1;
                     end
                end

            catch ME_target
                fprintf('!! ERROR processing target %s: %s\n', currentTargetPathOrig, ME_target.message);
                fprintf('   Stack trace:\n'); for k=1:length(ME_target.stack), fprintf('     File: %s, Name: %s, Line: %d\n', ME_target.stack(k).file, ME_target.stack(k).name, ME_target.stack(k).line); end
                skippedCount = skippedCount + 1;
                if ~isempty(figHandle) && isgraphics(figHandle), close(figHandle); end
            end % End try-catch for target processing
            fprintf('---\n'); % Separator
        end % End for loop through target subsystems

        totalTime = toc(startTime);

        % --- Close and Delete Copy (handled by cleanupObj) ---
        fprintf('\n--- Temporary copy will now be cleaned up automatically ---\n');

        % --- Apply Mask Updates to ORIGINAL Model ---
        fprintf('\n--- Applying Mask Updates to Original Model (%s) ---\n', baseModelName);
        if config.updateMaskImage && ~isempty(maskUpdatesToDo)
            if isempty(find_system('SearchDepth', 0, 'Name', baseModelName)), fprintf('  Reloading original model: %s...\n', baseModelName); load_system(baseModelName); end
            numMaskUpdates = length(maskUpdatesToDo); fprintf('  Performing %d mask update(s)...\n', numMaskUpdates);
            for idx = 1:numMaskUpdates
                maskInfo = maskUpdatesToDo{idx};
                targetPathOrig = maskInfo{1}; % Original path
                imageBaseNameForMask = maskInfo{2}; % Base name (e.g., Subsystem_h123)
                availableViewDirsForMask = maskInfo{3}; % Cell array of dir names {'iso', 'az+45_el+30'} or {'4V'}
                defaultViewSubDirForMask = maskInfo{4}; % Default view dir name 'iso' or '4V'

                try targetDisplayNameOrig = get_param(targetPathOrig, 'Name'); catch, targetDisplayNameOrig = targetPathOrig; end
                 fprintf('  Updating mask for %s...\n', targetDisplayNameOrig);
                 try
                    proceedWithUpdate = true;
                    if ~config.overwriteMaskDisplay
                        currentMaskDisplay = get_param(targetPathOrig, 'MaskDisplay'); maskIconOpaque = get_param(targetPathOrig,'MaskIconOpaque');
                        if ~isempty(strtrim(currentMaskDisplay)) || ~isempty(strtrim(maskIconOpaque)), fprintf('    Skipping MaskDisplay/MaskIconOpaque update (already has content and overwrite disabled).\n'); proceedWithUpdate = false; end
                    end
                    if proceedWithUpdate
                        % --- Set Mask Parameters ---
                        % Combine available views into a pipe-separated string for the popup
                        availableViewsStr = strjoin(availableViewDirsForMask, '|');
                        try
                            fprintf('    Setting mask parameter ''imageBaseName'' to: %s\n', imageBaseNameForMask);
                            set_param(targetPathOrig, 'imageBaseName', imageBaseNameForMask);
                            fprintf('    Setting mask parameter ''availableViews'' to: %s\n', availableViewsStr);
                            set_param(targetPathOrig, 'availableViews', availableViewsStr);
                            fprintf('    Setting mask parameter ''ViewSelection'' to default: %s\n', defaultViewSubDirForMask);
                            set_param(targetPathOrig, 'ViewSelection', defaultViewSubDirForMask);
                             modelNeedsSaving = true; % Mark for saving if params set
                        catch ME_setParam
                             fprintf('    ** WARNING: Could not set mask parameters for %s. Mask selection might not work. Error: %s\n', targetDisplayNameOrig, ME_setParam.message);
                             fprintf('       (Ensure mask parameters ''imageBaseName''(Edit,Hidden), ''availableViews''(Edit,Hidden), ''ViewSelection''(Popup) exist on the block mask.)\n');
                        end

                        % --- Set Default Mask Display ---
                         % Construct path for the DEFAULT image
                         if strcmp(defaultViewSubDirForMask, '4V') % Special case for multi-view
                             imageNameOnly = [imageBaseNameForMask '_4V']; % Add suffix back
                             viewSubDirForCmd = ''; % No subdir for multi-view image path
                             baseDirForCmd = fullfile(config.outputDirBase, '_MultiView'); % Different base dir
                         else % Single-view case
                             imageNameOnly = imageBaseNameForMask; % No suffix needed
                             viewSubDirForCmd = defaultViewSubDirForMask; % Use the default view subdir
                             baseDirForCmd = fullfile(config.outputDirBase, '_SingleView'); % Base dir for single view
                         end
                         imgExtOnly = ['.' config.imageFormat];

                         if config.maskImageUseRelativePath
                             imagePathForCmd = fullfile(viewSubDirForCmd, [imageNameOnly, imgExtOnly]);
                             imagePathForCmd = strrep(imagePathForCmd, '\', '/'); % Use forward slashes
                             fprintf('    Using relative path for default image: %s\n', imagePathForCmd);
                         else % Absolute path case
                             absPath = fullfile(baseDirForCmd, viewSubDirForCmd, [imageNameOnly, imgExtOnly]);
                             imagePathForCmd = strrep(absPath, '\', '\\');
                             fprintf('    Using absolute path for default image: %s\n', imagePathForCmd);
                         end

                         ports = get_param(targetPathOrig, 'Ports'); portCmds = {};
                         for p_in = 1:ports(1), portCmds{end+1} = sprintf('port_label(''input'', %d, ''In%d'');', p_in, p_in); end; for p_out = 1:ports(2), portCmds{end+1} = sprintf('port_label(''output'', %d, ''Out%d'');', p_out, p_out); end
                         mainImageCmd = sprintf('image(''%s'');', imagePathForCmd); % No ',center'
                         maskCmd = sprintf('%s\n%s', mainImageCmd, strjoin(portCmds, '\n')); fprintf('    Mask Command (Default View): %s\n', maskCmd);
                         set_param(targetPathOrig, 'MaskDisplay', maskCmd);
                         set_param(targetPathOrig, 'MaskIconOpaque', 'opaque-with-ports');
                         fprintf('    Default mask display updated successfully.\n');
                         modelNeedsSaving = true; % Also mark if display set
                    end % end proceed update
                 catch ME_mask_apply, fprintf('  !! WARNING: Could not update mask for %s: %s\n', targetDisplayNameOrig, ME_mask_apply.message); end % End try apply mask
            end % End for idx mask updates
        elseif ~config.updateMaskImage, fprintf('  Mask update skipped (disabled in config).\n');
        else fprintf('  No mask updates to perform.\n'); end

        % --- Save ORIGINAL Model Automatically ---
        if modelNeedsSaving && config.autoSaveModel
            fprintf('\n--- Saving Original Model Automatically ---\n');
            try set_param(baseModelName, 'Dirty', 'off'); save_system(baseModelName); fprintf('Model "%s" saved successfully.\n', baseModelName);
            catch ME_save, fprintf('** WARNING: Auto-save failed: %s\n** Please save manually.**\n', ME_save.message); end
        elseif modelNeedsSaving && ~config.autoSaveModel
             fprintf('\n******************************************************\n'); fprintf('*** Model mask icons have been updated.              ***\n'); fprintf('*** Auto-save disabled. Please SAVE the model (%s). ***\n', baseModelName); fprintf('******************************************************\n');
        elseif ~modelNeedsSaving, fprintf('\nOriginal model was not modified, no save action needed.\n'); end

        fprintf('STL Plotting Export process complete.\n');

    catch ME_Overall % Catch any errors not caught elsewhere
        fprintf('\n!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!\n'); fprintf('!! OVERALL ERROR in executeExport: %s\n', ME_Overall.message); fprintf('!! Error Identifier: %s\n', ME_Overall.identifier); fprintf('   Stack:\n'); for k_stack = 1:length(ME_Overall.stack), fprintf('     File: %s, Name: %s, Line: %d\n', ME_Overall.stack(k_stack).file, ME_Overall.stack(k_stack).name, ME_Overall.stack(k_stack).line); end; fprintf('!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!\n');
        % cleanupObj will run now to clean up the copy
    end % End Main TRY block

end % END FUNCTION executeExport


% --- Helper function for cleanup ---
function cleanupCopyPlotting(tempModelName) % Renamed slightly
    fprintf('\n--- Starting Cleanup: Delete Temporary Copy (Plotting) --- \n');
    try if ~isempty(find_system('SearchDepth', 0, 'Name', tempModelName)), close_system(tempModelName, 0); fprintf('  Model copy "%s" closed.\n', tempModelName); else fprintf('  Model copy "%s" was already closed.\n', tempModelName); end; if exist([tempModelName '.slx'], 'file'), delete([tempModelName '.slx']); fprintf('  Model copy file "%s.slx" successfully deleted.\n', tempModelName); else fprintf('  Model copy file "%s.slx" not found for deletion.\n', tempModelName); end
    catch ME_cleanup, warning('Error during cleanup of model copy "%s": %s', tempModelName, ME_cleanup.message); end
     fprintf('--- Cleanup Complete --- \n');
end % End function cleanupCopyPlotting
