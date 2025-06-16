function [figHandleOut, status, imageFileName] = plotAndSaveGroupGeometry(allVertices, allFaces, allColors, allOpacities, targetW, targetH, outputNameBase, groupPath, config)
% Creates plot with MULTIPLE geometries, sets up figure/paper, saves using print, verifies.
% RETURNS: figure handle (or empty if closed), status (true=success), image filename.

    figHandle = [];         % Initialize handle
    figHandleOut = [];      % Output handle
    status = false;         % Default status
    imageFileName = '';     % Initialize output filename

    % Pre-assign handle output in case of early exit
    figHandleOut = figHandle;
    if isempty(allVertices)
        fprintf('  ERROR: No vertices provided to plotAndSaveGroupGeometry.\n');
        return;
    end

    try
        % Calculate Target Print Size in Inches
        targetWidthInches = targetW / config.exportResolution;
        targetHeightInches = targetH / config.exportResolution;

        % Calculate Combined Bounding Box
        combinedVertices = vertcat(allVertices{:});
        minX = min(combinedVertices(:,1)); maxX = max(combinedVertices(:,1)); minY = min(combinedVertices(:,2)); maxY = max(combinedVertices(:,2)); minZ = min(combinedVertices(:,3)); maxZ = max(combinedVertices(:,3));
        rangeX = maxX - minX; rangeY = maxY - minY; rangeZ = maxZ - minZ; maxRange = max([rangeX, rangeY, rangeZ]);
        if maxRange == 0, maxRange = 1; end; centerX = (minX + maxX) / 2;
        centerY = (minY + maxY) / 2; centerZ = (minZ + maxZ) / 2;
        halfRangePadded = maxRange / 2 * config.orthoViewPadding; commonXLim = [centerX - halfRangePadded, centerX + halfRangePadded];
        commonYLim = [centerY - halfRangePadded, centerY + halfRangePadded];
        commonZLim = [centerZ - halfRangePadded, centerZ + halfRangePadded];

        % --- Plotting ---
        figHandle = figure('Visible', 'off', 'Units', 'pixels', 'Position', [100 100 targetW targetH]);

        numGeometries = length(allVertices);
        if config.generateMultiView
            % Multi-view plotting
             fprintf('  Plotting 4 views for %d geometries...\n', numGeometries);
             t = tiledlayout(figHandle, 2, 2, 'Padding', config.tiledLayoutPadding, 'TileSpacing', config.tiledLayoutSpacing); t.Title.String = ''; views = {[0, 0],'Front (Y-Z)'; [90, 0],'Side (X-Z)';
             [0, 90],'Top (X-Y)'; config.singleViewSetting,'Isometric'};
             for v = 1:4, ax = nexttile(t); hold(ax, 'on');
                 for k = 1:numGeometries % Plot each geometry with its color and opacity
                     patch(ax, 'Faces', allFaces{k}, 'Vertices', allVertices{k}, ...
                         'FaceColor', allColors{k}, 'FaceAlpha', allOpacities{k}, ... % Use opacity here
                         'EdgeColor', 'none', 'FaceLighting', 'gouraud', ...
                         'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, 'SpecularStrength', 0.9, ...
                         'SpecularExponent', 25, 'BackFaceLighting', 'reverselit');
                 end;
                 hold(ax, 'off'); camlight(ax, 'headlight'); material(ax, 'dull'); axis(ax, 'image'); view(ax, views{v, 1}(1), views{v, 1}(2)); if config.showTitle, title(ax, views{v, 2}); end;
                 isOrthoView = (v <= 3); if isOrthoView, xlim(ax, commonXLim); ylim(ax, commonYLim); zlim(ax, commonZLim); else axis(ax, 'tight'); end; axis(ax, 'off');
             end
        else % Single View
             fprintf('  Plotting single view for %d geometries...\n', numGeometries);
             t = tiledlayout(figHandle, 1, 1, 'Padding', config.tiledLayoutPadding, 'TileSpacing', config.tiledLayoutSpacing); t.Title.String = ''; ax = nexttile(t); hold(ax, 'on');
             for k = 1:numGeometries % Plot each geometry with its color and opacity
                 patch(ax, 'Faces', allFaces{k}, 'Vertices', allVertices{k}, ...
                     'FaceColor', allColors{k}, 'FaceAlpha', allOpacities{k}, ... % Use opacity here
                     'EdgeColor', 'none', 'FaceLighting', 'gouraud', ...
                     'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, 'SpecularStrength', 0.9, ...
                     'SpecularExponent', 25, 'BackFaceLighting', 'reverselit');
             end;
             hold(ax, 'off'); camlight(ax, 'headlight'); material(ax, 'dull'); axis(ax, 'image'); axis(ax, 'tight'); viewTitle = '';
             if isnumeric(config.singleViewSetting) && numel(config.singleViewSetting) == 2, view(ax, config.singleViewSetting(1), config.singleViewSetting(2)); viewTitle = sprintf('View [%.0f, %.0f]', config.singleViewSetting(1), config.singleViewSetting(2)); elseif isequal(config.singleViewSetting, 3) || ...
                 (ischar(config.singleViewSetting) && any(strcmpi(config.singleViewSetting,{'iso','isometric'}))), view(ax, 3); viewTitle = 'Isometric View'; else, warning('plotAndSaveGroupGeometry:InvalidViewSetting','Invalid singleViewSetting value. Using default.'); view(ax, 3);
                 viewTitle = 'Default 3D View'; end; if config.showTitle, groupDisplayName = iff(strcmp(groupPath, bdroot(config.modelName)), config.modelName, get_param(groupPath, 'Name'));
                 title(ax, {sprintf('Subsystem: %s', groupDisplayName); sprintf('%d Solids', numGeometries); viewTitle}, 'Interpreter', 'none'); end; if config.showSingleViewAxis, grid(ax, 'on'); xlabel(ax, 'X'); ylabel(ax, 'Y');
                 zlabel(ax, 'Z'); axis(ax, 'on'); axis(ax,'image'); axis(ax,'tight'); else axis(ax, 'off'); end
        end

        % --- Prepare Figure for Printing ---
        figHandle.PaperUnits = 'inches';
        figHandle.PaperPosition = [0 0 targetWidthInches targetHeightInches];
        figHandle.PaperPositionMode = 'manual';

        % <<< Ensure Opaque Background Export >>>
        % Keep figure/axes background color as default (usually white)
        % Ensure InvertHardcopy is 'on' for standard opaque background printing
        set(figHandle, 'InvertHardcopy', 'on');
        % <<< End Opaque Background Setting >>>


        % --- *** Add Suffix for Multi-View *** ---
        if config.generateMultiView
            outputNameBase = [outputNameBase '_4V']; % Append suffix
            fprintf('  Appended "_4V" suffix for multi-view filename base: %s\n', outputNameBase);
        end
        % --- *** End Suffix Modification *** ---


        % --- Saving using PRINT command ---
        imageFileName = fullfile(config.outputDir, [outputNameBase '.' config.imageFormat]);
        printCmdStr = sprintf('-r%d', config.exportResolution);
        printDevice = ['-d' config.imageFormat];

        fprintf('  Saving group to %s using print command...\n', imageFileName);
        print(figHandle, printDevice, printCmdStr, imageFileName);
        fprintf('  Saved group image: %s\n', imageFileName);
        status = true; % Saved successfully

        % --- Verify Dimensions ---
        pause(0.1);
        try imgInfo = imfinfo(imageFileName); if numel(imgInfo) > 1, imgInfo = imgInfo(1); end; actualWidth = imgInfo.Width; actualHeight = imgInfo.Height;
            dpiX = []; dpiY = []; if isfield(imgInfo,'XResolution'), dpiX = imgInfo.XResolution; end; if isfield(imgInfo,'YResolution'), dpiY = imgInfo.YResolution; end;
            if actualWidth ~= targetW || actualHeight ~= targetH, fprintf('  ** WARNING: Dimension mismatch! Expected [%d x %d], Actual [%d x %d]. File: %s\n', targetW, targetH, actualWidth, actualHeight, imageFileName);
            else fprintf('  Dimensions verified: [%d x %d].\n', actualWidth, actualHeight); end;
            if ~isempty(dpiX) && ~isempty(dpiY), fprintf('  Resolution info found in file: X=%d, Y=%d DPI.\n', dpiX, dpiY);
            elseif ~isempty(dpiX), fprintf('  Resolution info found in file: X=%d DPI (Y missing).\n', dpiX);
            else fprintf('  Resolution info not found or incomplete in file.\n'); end;
        catch ME_info, fprintf('  ** WARNING: Could not verify dimensions/DPI for %s. Error: %s\n', imageFileName, ME_info.message);
        end

    catch ME_plotSave
        fprintf('  !! ERROR during plotting/saving group %s: %s\n', outputNameBase, ME_plotSave.message);
         fprintf('     Stack trace:\n'); for k=1:length(ME_plotSave.stack), fprintf('       File: %s, Name: %s, Line: %d\n', ME_plotSave.stack(k).file, ME_plotSave.stack(k).name, ME_plotSave.stack(k).line); end
         status = false; % Failed
         imageFileName = ''; % Ensure filename is empty on failure
    end

    % --- Cleanup / Figure Handling ---
    if ~isempty(figHandle) && isgraphics(figHandle)
        if ~config.keepFiguresOpen
            close(figHandle);
            figHandleOut = []; % No handle to return
        else
            figHandle.Visible = 'on'; % Make it visible
            figHandleOut = figHandle; % Return handle
            fprintf('  Figure kept open: %s\n', figHandle.Name); % Give some feedback
        end
    end

end % END FUNCTION plotAndSaveGroupGeometry