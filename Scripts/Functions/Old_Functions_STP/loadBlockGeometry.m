function [vertices, faces, blockColor, blockOpacity, fileInfo, status] = loadBlockGeometry(blockPath, config)
% Loads geometry (STL/STEP), gets file info, parses color and opacity.

    vertices = []; faces = []; status = false;
    blockColor = [0.8, 0.8, 0.8]; % Default color
    blockOpacity = 1.0;           % Default opacity (fully opaque)
    fileInfo = struct('baseName','','ext','','fullName','');
    try
        % Get File Name Parameter
        fileNameParam = get_param(blockPath, 'ExtGeomFileName');
        if isempty(fileNameParam)
            fprintf('  ERROR: File name parameter is empty for block %s.\n', get_param(blockPath,'Name'));
            return; % status remains false
        end

        % Store original file name parts before resolving path
        [~, fileInfo.baseName, fileInfo.ext] = fileparts(fileNameParam);
        % Check File Existence (handles relative paths)
        fileExists = exist(fileNameParam, 'file') == 2 || exist(fileNameParam, 'file') == 7;
        resolvedFileName = fileNameParam; % Start with original name
        if ~fileExists
            modelFilePath = which(config.modelName); % Use model name from config
            if ~isempty(modelFilePath)
                potentialPath = fullfile(fileparts(modelFilePath), fileNameParam);
                if exist(potentialPath, 'file') == 2 || exist(potentialPath, 'file') == 7
                     resolvedFileName = potentialPath;
                     fileExists = true;
                     fprintf('  Info: Found geometry file relative to model: %s\n', resolvedFileName);
                 end
            end
        end
        if ~fileExists
            fprintf('  ERROR: Geometry file not found: %s for block %s\n', fileNameParam, get_param(blockPath,'Name'));
            return; % status remains false
        end
        fileInfo.fullName = resolvedFileName; % Store the path that exists

        % --- Color Parsing ---
        visPropMode = get_param(blockPath, 'GraphicVisPropType');
        colorFound = false;
        if strcmp(visPropMode, 'SimpleVisualProperties') || strcmp(visPropMode, 'AdvancedVisualProperties')
            try
                colorStr = get_param(blockPath, 'GraphicDiffuseColor');
                bc = str2num(colorStr); %#ok<ST2NM>
                 if isnumeric(bc) && numel(bc)==3 % Check for 3 (RGB)
                    blockColor=bc(1:3); % Take RGB
                    if any(bc(1:3)>1), blockColor=bc(1:3)/255; end; % Normalize if needed
                    colorFound=true;
                 else
                     fprintf('  Warn: Could not parse 3-element RGB color from %s for block %s. Using default.\n', colorStr, get_param(blockPath,'Name'));
                 end;
            catch ME_col
                 fprintf('  Warn: Error parsing color for block %s: %s. Using default.\n', get_param(blockPath,'Name'), ME_col.message);
            end %#ok<*CTCH>
        end
        if ~colorFound && ~strcmp(visPropMode, 'FromFileVisualProperties')
            fprintf('  Info: Using default grey color for block %s.\n', get_param(blockPath,'Name'));
        end

        % --- Opacity Parsing --- <<<< CORRECTED SECTION >>>>
        opacityFound = false;
        try
            % Use GraphicOpacity parameter directly
            opacityVal = get_param(blockPath, 'GraphicOpacity');
            if ischar(opacityVal) % If parameter returns a string, convert it
                opacityNum = str2num(opacityVal); %#ok<ST2NM>
            else % Assume it's already numeric
                opacityNum = opacityVal;
            end

            if isnumeric(opacityNum) && isscalar(opacityNum) && opacityNum >= 0 && opacityNum <= 1
                blockOpacity = opacityNum;
                opacityFound = true;
            else
                 fprintf('  Warn: Invalid GraphicOpacity value "%s" for block %s. Using default 1.0.\n', mat2str(opacityVal), get_param(blockPath,'Name'));
                 blockOpacity = 1.0; % Default to opaque on error
            end
        catch ME_op
            fprintf('  Warn: Could not get/parse GraphicOpacity for block %s. Error: %s. Using default 1.0.\n', get_param(blockPath,'Name'), ME_op.message);
            blockOpacity = 1.0; % Default to opaque if parameter doesn't exist or errors
        end

        fprintf('  Info: Parsed Color=[%.2f %.2f %.2f], Opacity=%.2f for block %s\n', blockColor(1), blockColor(2), blockColor(3), blockOpacity, get_param(blockPath,'Name'));


        % --- Geometry Loading ---
        geometryLoaded = false;
        fprintf('  Loading geometry from: %s\n', resolvedFileName);
        if strcmpi(fileInfo.ext, '.stl')
            try tri = stlread(resolvedFileName);
                vertices = tri.Points; faces = tri.ConnectivityList; geometryLoaded = true;
            catch ME_stl, fprintf('  ERROR reading STL: %s\n', ME_stl.message); return;
            end
        elseif any(strcmpi(fileInfo.ext, {'.step', '.stp'}))
            if ~config.hasPdeToolbox, fprintf('  ERROR: PDE Toolbox needed for STEP/STP and is missing.\n');
                return; end
            try gm = importGeometry(resolvedFileName);
                mesh = generateMesh(gm, 'Hmax', config.meshMaxEdgeLength, 'GeometricOrder', 'linear');
                 if isfield(mesh,'Nodes') && size(mesh.Nodes, 2) == 3 && isfield(mesh,'Elements') && ~isempty(mesh.Elements)
                    if size(mesh.Nodes,1)~=3, mesh.Nodes = mesh.Nodes'; end
                    if size(mesh.Elements,1)~=3 && size(mesh.Elements,1)~=4 , mesh.Elements = mesh.Elements'; end
                    TR = triangulation(mesh.Elements', mesh.Nodes');
                    [surfaceFaces, surfaceVerticesIdx] = freeBoundary(TR);
                    vertices = mesh.Nodes(:, surfaceVerticesIdx)'; faces = surfaceFaces; geometryLoaded = true;
                 elseif isfield(mesh,'Nodes') && size(mesh.Nodes, 2) == 2 && isfield(mesh,'Elements') && ~isempty(mesh.Elements)
                    if size(mesh.Nodes,1)~=2, mesh.Nodes = mesh.Nodes'; end
                    if size(mesh.Elements,1)~=3 && size(mesh.Elements,1)~=4 , mesh.Elements = mesh.Elements'; end
                    vertices = [mesh.Nodes' zeros(size(mesh.Nodes,2),1)];
                    faces = mesh.Elements'; geometryLoaded = true;
                    fprintf('  Warn: 2D mesh loaded from STEP/STP.\n');
                 else, fprintf('  ERROR: Could not extract surface from STEP/STP mesh.\n'); return;
                 end
            catch ME_step, fprintf('  ERROR processing STEP/STP: %s\n', ME_step.message);
                return; end
        else
            fprintf('  ERROR: Unsupported file type: %s.\n', fileInfo.ext);
            return;
        end

        status = geometryLoaded;

    catch ME_load
         fprintf('  !! UNEXPECTED ERROR in loadBlockGeometry for block %s: %s\n', get_param(blockPath,'Name'), ME_load.message);
         status = false;
    end

end % END FUNCTION loadBlockGeometry