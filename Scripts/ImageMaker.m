% --- Configuration ---
modelName = 'SUV_colored'; % Set specific model name
outputDir = 'geometry_images_print_options'; % Changed output dir name
imageFormat = 'png';        % Image format for print command driver (-dpng)

% --- View Configuration ---
generateMultiView = false;    % Set to true for 4-view
%generateMultiView = true;     % Example: uncomment to test multi-view
showTitle = true;         % SET TO true TO INCLUDE TITLES, false TO HIDE
showSingleViewAxis = true;% SET TO true TO INCLUDE AXIS/GRID/LABELS in single view, false TO HIDE

% Settings for Single View (only used if generateMultiView is false)
singleViewSetting = [-45, 30]; % Example: Isometric view

% --- Dynamic Figure Size Configuration ---
useDynamicFigureSize = true; % Set to true to size based on parent subsystem, false for fixed size
minFigureSize = 400;        % Minimum width/height in pixels for dynamic sizing
maxFigureSize = 1600;        % Maximum width/height in pixels for dynamic sizing
defaultFigureWidth = 800;    % Fixed/Default width if not using dynamic size or block is at root
defaultFigureHeight = 800;   % Fixed/Default height

% --- Advanced Configuration ---
meshMaxEdgeLength = Inf;      % Max element edge length for generateMesh (STEP/STP only)
orthoViewPadding = 1.1;       % Padding factor for view limits in Front/Side/Top views (1.0 = no padding)
% Padding/Spacing for tiled layout. Use 'normal' or 'loose' padding if titles/labels get clipped.
tiledLayoutPadding = 'compact';
tiledLayoutSpacing = 'compact';
exportResolution = 150;       % Resolution (DPI) for print command (-r<DPI>)

% --- Script ---
if generateMultiView
    fprintf('Starting Multi-View Geometry image generation (using print, with options) for model: %s\n', modelName);
    outputDir = [outputDir '_MultiView'];
else
    fprintf('Starting Single-View Geometry image generation (using print, with options) for model: %s\n', modelName);
     outputDir = [outputDir '_SingleView'];
end
startTime = tic;

% Check PDE Toolbox
hasPdeToolbox = license('test', 'PDE_Toolbox');
if hasPdeToolbox, fprintf('PDE Toolbox found.\n'); else fprintf('PDE Toolbox not found. STEP/STP files will be skipped.\n'); end

% Load model
try load_system(modelName); fprintf('Model "%s" loaded.\n', modelName);
catch ME_load, error('Failed to load model "%s". Error: %s', modelName, ME_load.message); end

% Create output directory
if ~exist(outputDir, 'dir'), mkdir(outputDir); fprintf('Created output directory: %s\n', outputDir); end

% Find blocks
solidBlocks = find_system(modelName, 'FollowLinks', 'on', 'LookUnderMasks', 'all', 'ReferenceBlock', sprintf('sm_lib/Body Elements/File Solid'));
fprintf('Found %d File Solid blocks.\n', length(solidBlocks));

processedCount = 0; skippedCount = 0;

for i = 1:length(solidBlocks)
    blockPath = solidBlocks{i};
    blockName = get_param(blockPath, 'Name');
    fprintf('Processing block: %s\n', blockPath);

    figHandle = []; vertices = []; faces = []; geometryLoaded = false; t = [];

    try
        % --- Get file name, color, geometry data ---
        fileNameParam = get_param(blockPath, 'ExtGeomFileName');
        [filePath, fileBaseName, fileExt] = fileparts(fileNameParam);
        visPropMode = get_param(blockPath, 'GraphicVisPropType');
        blockColor = [0.8, 0.8, 0.8]; colorFound = false;
        if strcmp(visPropMode, 'SimpleVisualProperties'), try colorStr = get_param(blockPath, 'GraphicDiffuseColor'); bc = str2num(colorStr); if isnumeric(bc) && (numel(bc)==3 || numel(bc)==4), blockColor=bc(1:3); if any(bc(1:3)>1), blockColor=bc(1:3)/255; end; colorFound=true; end; catch; end
        elseif strcmp(visPropMode, 'AdvancedVisualProperties'), try colorStr = get_param(blockPath, 'GraphicDiffuseColor'); bc = str2num(colorStr); if isnumeric(bc) && (numel(bc)==3 || numel(bc)==4), blockColor=bc(1:3); if any(bc(1:3)>1), blockColor=bc(1:3)/255; end; colorFound=true; end; catch; end; end

        % --- File Existence Check ---
        if isempty(fileNameParam), fprintf(' Skip: File name empty.\n'); skippedCount = skippedCount + 1; continue; end
        fileExists = exist(fileNameParam, 'file') == 2 || exist(fileNameParam, 'file') == 7;
        if ~fileExists, modelFilePath = which(modelName); if ~isempty(modelFilePath), potentialPath = fullfile(fileparts(modelFilePath), fileNameParam); if exist(potentialPath, 'file') == 2 || exist(potentialPath, 'file') == 7, fileNameParam = potentialPath; fileExists = true; end; end; end
        if ~fileExists, fprintf(' ERROR: File not found: %s\n', fileNameParam); skippedCount = skippedCount + 1; continue; end

        % --- Geometry Loading ---
        if strcmpi(fileExt, '.stl'), try tri = stlread(fileNameParam); vertices = tri.Points; faces = tri.ConnectivityList; geometryLoaded = true; catch ME_stl, fprintf(' ERROR reading STL: %s\n', ME_stl.message); skippedCount = skippedCount + 1; continue; end
        elseif any(strcmpi(fileExt, {'.step', '.stp'}))
            if ~hasPdeToolbox, fprintf(' Skip: PDE Toolbox needed.\n'); skippedCount = skippedCount + 1; continue; end
            try gm = importGeometry(fileNameParam); mesh = generateMesh(gm, 'Hmax', meshMaxEdgeLength, 'GeometricOrder', 'linear');
                 if isfield(mesh,'Nodes') && size(mesh.Nodes, 2) == 3 && isfield(mesh,'Elements') && ~isempty(mesh.Elements), if size(mesh.Nodes,1)~=3, mesh.Nodes = mesh.Nodes'; end; if size(mesh.Elements,1)~=3 && size(mesh.Elements,1)~=4 , mesh.Elements = mesh.Elements'; end; TR = triangulation(mesh.Elements', mesh.Nodes'); [surfaceFaces, surfaceVerticesIdx] = freeBoundary(TR); vertices = mesh.Nodes(:, surfaceVerticesIdx)'; faces = surfaceFaces; geometryLoaded = true;
                elseif isfield(mesh,'Nodes') && size(mesh.Nodes, 2) == 2 && isfield(mesh,'Elements') && ~isempty(mesh.Elements), if size(mesh.Nodes,1)~=2, mesh.Nodes = mesh.Nodes'; end; if size(mesh.Elements,1)~=3 && size(mesh.Elements,1)~=4 , mesh.Elements = mesh.Elements'; end; vertices = [mesh.Nodes' zeros(size(mesh.Nodes,2),1)]; faces = mesh.Elements'; geometryLoaded = true;
                 else, fprintf(' ERROR: Could not extract surface.\n'); skippedCount = skippedCount + 1; continue; end
            catch ME_step, fprintf(' ERROR processing STEP/STP: %s\n', ME_step.message); skippedCount = skippedCount + 1; continue; end
        else, fprintf(' Skip: Unsupported file: %s\n', fileExt); skippedCount = skippedCount + 1; continue; end

        % --- Validation Step ---
        validGeometry = false;
        if geometryLoaded && ~isempty(vertices) && ~isempty(faces) && isnumeric(faces) && ismatrix(faces) && size(faces,2)==3 && isnumeric(vertices) && ismatrix(vertices) && size(vertices,2)==3 && all(mod(faces(:),1)==0) && all(faces(:)>=1) && all(faces(:)<=size(vertices,1))
                 validGeometry = true;
        end
        if ~validGeometry, fprintf(' Skip: Invalid geometry data found.\n'); skippedCount = skippedCount + 1; continue; end

        % --- Determine Target Figure Size in Pixels ---
        currentFigW = defaultFigureWidth; currentFigH = defaultFigureHeight;
        if useDynamicFigureSize
            parentPath = get_param(blockPath, 'Parent');
            try if ~strcmp(parentPath, bdroot(blockPath)), parentPosition = get_param(parentPath, 'Position'); w_raw = parentPosition(3) - parentPosition(1); h_raw = parentPosition(4) - parentPosition(2); if w_raw > 0 && h_raw > 0, w = w_raw; h = h_raw; else w = defaultFigureWidth; h = defaultFigureHeight; end; aspectRatio = w / h; scaleFactor = 1.0; if w > maxFigureSize || h > maxFigureSize, if aspectRatio >= 1, scaleFactor = maxFigureSize / w; else scaleFactor = maxFigureSize / h; end; end; if w * scaleFactor < minFigureSize || h * scaleFactor < minFigureSize, if w * scaleFactor < minFigureSize && h * scaleFactor < minFigureSize, if aspectRatio >= 1, scaleFactor = minFigureSize / h; else scaleFactor = minFigureSize / w; end; elseif w * scaleFactor < minFigureSize, scaleFactor = minFigureSize / w; else scaleFactor = minFigureSize / h; end; end; w = w * scaleFactor; h = h * scaleFactor; if w > maxFigureSize || h > maxFigureSize, if aspectRatio >= 1, scaleFactor = maxFigureSize / w; else scaleFactor = maxFigureSize / h; end; w = w * scaleFactor; h = h * scaleFactor; end; currentFigW = round(w); currentFigH = round(h); end; catch; end
        end
        fprintf('  Target image size (pixels): [%d x %d] @ %d DPI\n', currentFigW, currentFigH, exportResolution);

        % --- Calculate Target Print Size in Inches ---
        targetWidthInches = currentFigW / exportResolution;
        targetHeightInches = currentFigH / exportResolution;

        % Calculate Bounding Box
        minX = min(vertices(:,1)); maxX = max(vertices(:,1)); minY = min(vertices(:,2)); maxY = max(vertices(:,2)); minZ = min(vertices(:,3)); maxZ = max(vertices(:,3));
        rangeX = maxX - minX; rangeY = maxY - minY; rangeZ = maxZ - minZ; maxRange = max([rangeX, rangeY, rangeZ]); if maxRange == 0, maxRange = 1; end
        centerX = (minX + maxX) / 2; centerY = (minY + maxY) / 2; centerZ = (minZ + maxZ) / 2;
        halfRangePadded = maxRange / 2 * orthoViewPadding;
        commonXLim = [centerX - halfRangePadded, centerX + halfRangePadded]; commonYLim = [centerY - halfRangePadded, centerY + halfRangePadded]; commonZLim = [centerZ - halfRangePadded, centerZ + halfRangePadded];

        % --- Plotting ---
        figHandle = figure('Visible', 'off', 'Units', 'pixels', 'Position', [100 100 currentFigW currentFigH]);

        if generateMultiView
            % --- Plotting Multi-View ---
            fprintf('  Plotting 4 views...\n');
            t = tiledlayout(figHandle, 2, 2, 'Padding', tiledLayoutPadding, 'TileSpacing', tiledLayoutSpacing);
            % Clear layout title (individual axes titles added below if showTitle is true)
            t.Title.String = '';

            views = {[0, 0],'Front (Y-Z)'; [90, 0],'Side (X-Z)'; [0, 90],'Top (X-Y)'; [-37.5, 30],'Isometric'};
            for v = 1:4
                ax = nexttile(t);
                patch(ax, 'Faces', faces, 'Vertices', vertices, 'FaceColor', blockColor, 'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, 'SpecularStrength', 0.9, 'SpecularExponent', 25, 'BackFaceLighting', 'reverselit');
                camlight(ax, 'headlight'); material(ax, 'dull'); axis(ax, 'image'); view(ax, views{v, 1}(1), views{v, 1}(2));

                 % Optionally add title to each tile
                if showTitle
                    title(ax, views{v, 2});
                end

                isOrthoView = (v <= 3);
                if isOrthoView, xlim(ax, commonXLim); ylim(ax, commonYLim); zlim(ax, commonZLim); else axis(ax, 'tight'); end

                % Keep multi-view axes off regardless of single view setting
                axis(ax, 'off');
            end

        else % Single View
            % --- Plotting Single-View ---
            fprintf('  Plotting single view...\n');
            t = tiledlayout(figHandle, 1, 1, 'Padding', tiledLayoutPadding, 'TileSpacing', tiledLayoutSpacing);
             % Clear layout title (axes title added below if showTitle is true)
            t.Title.String = '';

            ax = nexttile(t);
            patch(ax, 'Faces', faces, 'Vertices', vertices, 'FaceColor', blockColor, 'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, 'SpecularStrength', 0.9, 'SpecularExponent', 25, 'BackFaceLighting', 'reverselit');
            camlight(ax, 'headlight'); material(ax, 'dull'); axis(ax, 'image'); axis(ax, 'tight');

            % Set view
            viewTitle = ''; % Initialize empty title
            if isnumeric(singleViewSetting) && numel(singleViewSetting) == 2
                view(ax, singleViewSetting(1), singleViewSetting(2));
                viewTitle = sprintf('View [%.0f, %.0f]', singleViewSetting(1), singleViewSetting(2));
            elseif isequal(singleViewSetting, 3) || (ischar(singleViewSetting) && any(strcmpi(singleViewSetting,{'iso','isometric'})))
                 view(ax, 3);
                 viewTitle = 'Isometric View';
            else
                 warning('Invalid singleViewSetting.'); view(ax, 3);
                 viewTitle = 'Default 3D View';
            end

            % *** Conditionally set Title ***
            if showTitle
                 title(ax, {sprintf('Geometry: %s', blockName); sprintf('File: %s', [fileBaseName, fileExt]); viewTitle}, 'Interpreter', 'none');
            end

            % *** Conditionally set axis properties ***
            if showSingleViewAxis
                grid(ax, 'on');
                xlabel(ax, 'X'); ylabel(ax, 'Y'); zlabel(ax, 'Z');
                % Make sure axis visibility is on if labels/grid are shown
                axis(ax, 'on'); % Turn potential axis 'off' back 'on'
                axis(ax,'image'); % Re-apply axis image after turning on
                axis(ax,'tight'); % Re-apply axis tight
            else
                 axis(ax, 'off'); % Turn off all axis decorations
            end

        end % End if generateMultiView / else

        % --- Prepare Figure for Printing ---
        figHandle.PaperUnits = 'inches';
        figHandle.PaperPosition = [0 0 targetWidthInches targetHeightInches];
        figHandle.PaperPositionMode = 'manual';

        % --- Saving using PRINT command ---
        imageFileName = fullfile(outputDir, [matlab.lang.makeValidName(blockName) '_' fileBaseName '.' imageFormat]);
        try
             %fprintf('  Printing to %s using print command...\n', imageFileName);
             print(figHandle, '-dpng', sprintf('-r%d', exportResolution), imageFileName);
             fprintf('  Saved image: %s\n', imageFileName);

             % *** Verify image dimensions AND check default DPI ***
             pause(0.1); % Short pause
             try
                 imgInfo = imfinfo(imageFileName);
                 if numel(imgInfo) > 1, imgInfo = imgInfo(1); end

                 actualWidth = imgInfo.Width;
                 actualHeight = imgInfo.Height;
                 dpiX = []; dpiY = [];
                 if isfield(imgInfo,'XResolution'), dpiX = imgInfo.XResolution; end
                 if isfield(imgInfo,'YResolution'), dpiY = imgInfo.YResolution; end

                 if actualWidth ~= currentFigW || actualHeight ~= currentFigH
                     fprintf('  ** WARNING: Dimension mismatch! Expected [%d x %d], Actual [%d x %d]. File: %s\n', ...
                             currentFigW, currentFigH, actualWidth, actualHeight, imageFileName);
                 else
                     fprintf('  Dimensions verified: [%d x %d].\n', actualWidth, actualHeight);
                 end
                 if ~isempty(dpiX) && ~isempty(dpiY)
                     fprintf('  Resolution info found in file: X=%d, Y=%d DPI.\n', dpiX, dpiY);
                 elseif ~isempty(dpiX)
                      fprintf('  Resolution info found in file: X=%d DPI (Y missing).\n', dpiX);
                 else
                      fprintf('  Resolution info not found or incomplete in file.\n');
                 end

             catch ME_info
                 fprintf('  ** WARNING: Could not verify dimensions/DPI for %s. Error: %s\n', imageFileName, ME_info.message);
             end
             % *** END :: Verify image dimensions ***

        catch ME_print
             fprintf(' ERROR saving image using print: %s\n', ME_print.message);
             fprintf('   Stack trace:\n'); for k=1:length(ME_print.stack), fprintf('     File: %s, Name: %s, Line: %d\n', ME_print.stack(k).file, ME_print.stack(k).name, ME_print.stack(k).line); end
        end

        close(figHandle);
        figHandle = []; t = [];
        processedCount = processedCount + 1;

    catch ME_block
        fprintf('!! ERROR processing block %s: %s\n', blockPath, ME_block.message);
         fprintf('   Stack trace:\n'); for k=1:length(ME_block.stack), fprintf('     File: %s, Name: %s, Line: %d\n', ME_block.stack(k).file, ME_block.stack(k).name, ME_block.stack(k).line); end
        if ~isempty(figHandle) && isgraphics(figHandle), close(figHandle); end
        skippedCount = skippedCount + 1;
    end
    fprintf('---\n'); % Separator
end % End for loop

totalTime = toc(startTime);
fprintf('Finished Geometry image generation.\n');
fprintf('Processed %d blocks, Skipped %d blocks.\n', processedCount, skippedCount);
fprintf('Total time: %.2f seconds (%.2f min).\n', totalTime, totalTime/60);

% Optional: Open the output directory
% if ispc; try; system(['explorer "' outputDir '"']); catch; end % Windows
% elseif ismac; try; system(['open "' outputDir '"']); catch; end % macOS
% elseif isunix; try; system(['xdg-open "' outputDir '"']); catch; end % Linux
% end