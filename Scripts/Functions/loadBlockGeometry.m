function [vertices, faces, blockColor, blockOpacity, fileInfo, status] = loadBlockGeometry(blockPath, config) % Added blockOpacity back to output
% Loads geometry (STL ONLY), gets file info, parses color and opacity.
% USES slResolve to evaluate potential workspace variables in parameters.

    vertices = []; faces = []; status = false;
    blockColor = [0.8, 0.8, 0.8]; % Default color
    blockOpacity = 1.0;           % Default opacity (fully opaque)
    fileInfo = struct('baseName','','ext','','fullName','');
    blockNameForMsg = ''; % Initialize
    try
        blockNameForMsg = get_param(blockPath,'Name'); % Get name for messages early
    catch
         blockNameForMsg = ['handle ', num2str(blockPath,'%.16f')]; % Fallback if path invalid
    end

    try
        % Get File Name Parameter
        fileNameParam = get_param(blockPath, 'ExtGeomFileName');
        if isempty(fileNameParam)
            fprintf('  ERROR: File name parameter is empty for block %s.\n', blockNameForMsg);
            return; % status remains false
        end

        % Store original file name parts before resolving path
        [~, fileInfo.baseName, fileInfo.ext] = fileparts(fileNameParam);
        % Check File Existence (handles relative paths)
        fileExists = exist(fileNameParam, 'file') == 2 || exist(fileNameParam, 'file') == 7;
        resolvedFileName = fileNameParam;
        if ~fileExists
            % Using currentConfig.modelName which points to the temp copy if called from executeExport with copy
            modelPath = which(currentConfig.modelName);
            if ~isempty(modelPath)
                potentialPath = fullfile(fileparts(modelPath), fileNameParam);
                if exist(potentialPath, 'file') == 2 || exist(potentialPath, 'file') == 7
                     resolvedFileName = potentialPath; fileExists = true;
                     fprintf('  Info: Found geometry file relative to model: %s\n', resolvedFileName);
                 end
            end
        end
        if ~fileExists
            fprintf('  ERROR: Geometry file not found: %s for block %s\n', fileNameParam, blockNameForMsg);
            return; % status remains false
        end
        fileInfo.fullName = resolvedFileName;

        % --- Color Parsing using slResolve ---
        visPropMode = get_param(blockPath, 'GraphicVisPropType');
        colorFound = false;
        fprintf('  Parsing color for block %s...\n', blockNameForMsg);
        % Only attempt to get color if specified by block, not from file
        if strcmp(visPropMode, 'SimpleVisualProperties') || strcmp(visPropMode, 'AdvancedVisualProperties')
            colorInputStr = '[0.8 0.8 0.8]'; % Default input string
            try
                colorInputStr = get_param(blockPath, 'GraphicDiffuseColor');
                fprintf('    Got GraphicDiffuseColor parameter value: ''%s''\n', colorInputStr);
                % Use slResolve to evaluate the parameter string in the block's context
                resolvedColor = slResolve(colorInputStr, blockPath);

                if isnumeric(resolvedColor) && (numel(resolvedColor) == 3 || numel(resolvedColor) == 4)
                    % Value resolved correctly to a numeric array
                    tempColor = resolvedColor(1:3); % Take only RGB part
                    % Normalize if necessary (values > 1 indicate 0-255 range)
                    if any(tempColor > 1.001) % Use small tolerance for comparison
                        fprintf('    Color values > 1 detected, normalizing from [0-255] range.\n');
                        tempColor = tempColor / 255.0;
                    end
                    % Clamp values to ensure they are valid [0, 1]
                    tempColor(tempColor < 0) = 0;
                    tempColor(tempColor > 1) = 1;
                    blockColor = tempColor; % Assign validated color
                    colorFound = true;
                    fprintf('    Resolved color value: [%.3f %.3f %.3f]\n', blockColor(1), blockColor(2), blockColor(3));
                else
                     fprintf('    Warn: Resolved color value from ''%s'' is not a 3- or 4-element numeric array. Using default color.\n', colorInputStr);
                end
            catch ME_col
                 fprintf('    Warn: Could not resolve/validate GraphicDiffuseColor parameter ''%s''. Error: %s. Using default color.\n', colorInputStr, ME_col.message);
                 % Keep default color if slResolve or validation fails
            end
        else
             fprintf('  Info: Color is set to be derived FromFile or is invalid mode. Using default color.\n');
        end
        % Fallback message if no valid color was found through parsing
        if ~colorFound
            fprintf('  Info: Using default grey color [%.1f %.1f %.1f] for block %s.\n', blockColor(1), blockColor(2), blockColor(3), blockNameForMsg);
        end

        % --- Opacity Parsing using slResolve ---
        opacityFound = false;
        fprintf('  Parsing opacity for block %s...\n', blockNameForMsg);
        try
            opacityInput = get_param(blockPath, 'GraphicOpacity'); % Get value or variable name string
            % Display what was retrieved
            if ischar(opacityInput)
                fprintf('    Got GraphicOpacity parameter value: ''%s''\n', opacityInput);
            else % It might already be numeric if entered directly
                fprintf('    Got GraphicOpacity parameter value (numeric): %g\n', opacityInput);
            end

            % Use slResolve to evaluate the parameter in the block's context
            resolvedOpacity = slResolve(opacityInput, blockPath);

            % Validate the resolved value
            if isnumeric(resolvedOpacity) && isscalar(resolvedOpacity) && resolvedOpacity >= 0 && resolvedOpacity <= 1
                blockOpacity = resolvedOpacity;
                opacityFound = true;
                fprintf('    Resolved opacity value: %.3f\n', blockOpacity);
            else
                 fprintf('    Warn: Resolved opacity value is not a scalar numeric between 0 and 1. Using default 1.0.\n');
                 blockOpacity = 1.0; % Ensure default
            end
        catch ME_op
            fprintf('    Warn: Could not get/resolve/validate GraphicOpacity parameter. Error: %s. Using default 1.0.\n', ME_op.message);
            blockOpacity = 1.0; % Ensure default on error
        end
        % Fallback message if parsing failed somehow (should be caught by try-catch)
        if ~opacityFound
             fprintf('  Info: Using default opacity %.1f for block %s.\n', blockOpacity, blockNameForMsg);
        end


        % --- Geometry Loading (STL ONLY) ---
        geometryLoaded = false;
        fprintf('  Loading geometry from: %s\n', resolvedFileName);
        if strcmpi(fileInfo.ext, '.stl')
            try
                tri = stlread(resolvedFileName);
                vertices = tri.Points; 
                faces = tri.ConnectivityList; 
                geometryLoaded = true;
            catch ME_stl
                fprintf('  ERROR reading STL file %s for block %s: %s\n', fileInfo.fullName, blockNameForMsg, ME_stl.message);
                status = false; return; % Make sure status is false
            end
        else
            fprintf('  ERROR: Unsupported file type: %s for block %s. Only STL files are supported.\n', fileInfo.ext, blockNameForMsg);
             status = false; return; % Make sure status is false
        end

        status = geometryLoaded;

    catch ME_load
         fprintf('  !! UNEXPECTED ERROR in loadBlockGeometry for block %s: %s\n', blockNameForMsg, ME_load.message);
         status = false; % Ensure status is false on unexpected error
    end

end % END FUNCTION loadBlockGeometry