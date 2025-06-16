function [figHandleOut, status, imageFileName] = plotAndSaveGroupGeometry(allVertices, allFaces, allColors, allOpacities, targetW, targetH, outputNameBase, groupPath, config)
% Creates plot with MULTIPLE geometries, sets up figure/paper properties,
% saves using print command, verifies.
% Explicitly sets white background and uses print for size control.

    figHandle = []; status = false; imageFileName = ''; figHandleOut = figHandle; % Initialize
    if isempty(allVertices) && ~isempty(allFaces)
        fprintf('  WARNING in plotAndSaveGroupGeometry: allVertices is empty but allFaces is not! Skipping plot for %s.\n', outputNameBase);
        status = false; return;
    elseif isempty(allVertices)
         fprintf('  Info in plotAndSaveGroupGeometry: No vertices to plot for %s (allVertices is empty). Generating blank image.\n', outputNameBase);
    end

    try
        % Calculate Target Print Size in Inches (used for PaperPosition)
        targetWidthInches = targetW / config.exportResolution;
        targetHeightInches = targetH / config.exportResolution;

        % Calculate Combined Bounding Box
        if ~isempty(allVertices)
            combinedVertices = vertcat(allVertices{:});
            minX = min(combinedVertices(:,1)); maxX = max(combinedVertices(:,1)); minY = min(combinedVertices(:,2)); maxY = max(combinedVertices(:,2)); minZ = min(combinedVertices(:,3)); maxZ = max(combinedVertices(:,3));
            rangeX = maxX - minX; rangeY = maxY - minY; rangeZ = maxZ - minZ; maxRange = max([rangeX, rangeY, rangeZ]);
            if maxRange == 0, maxRange = 1; end; centerX = (minX + maxX) / 2; centerY = (minY + maxY) / 2; centerZ = (minZ + maxZ) / 2;
            halfRangePadded = maxRange / 2 * config.orthoViewPadding; commonXLim = [centerX - halfRangePadded, centerX + halfRangePadded]; commonYLim = [centerY - halfRangePadded, centerY + halfRangePadded]; commonZLim = [centerZ - halfRangePadded, centerZ + halfRangePadded];
        else
             commonXLim = [-1 1]; commonYLim = [-1 1]; commonZLim = [-1 1];
             fprintf('  Info in plotAndSaveGroupGeometry: Using default plot limits for empty geometry for %s.\n', outputNameBase);
        end

        % --- Plotting ---
        % Create figure with specific pixel size (print uses this indirectly via PaperPosition)
        figHandle = figure('Visible', 'off', 'Units', 'pixels', 'Position', [100 100 targetW targetH]);
        numGeometries = length(allVertices);

        if config.generateMultiView
            fprintf('  Plotting 4 views for %d geometries...\n', numGeometries);
             t = tiledlayout(figHandle, 2, 2, 'Padding', config.tiledLayoutPadding, 'TileSpacing', config.tiledLayoutSpacing); t.Title.String = ''; views = {[0, 0],'Front (Y-Z)'; [90, 0],'Side (X-Z)'; [0, 90],'Top (X-Y)'; config.singleViewSetting,'Isometric'};
             for v = 1:4
                 ax = nexttile(t); hold(ax, 'on'); axis(ax, 'equal');
                 for k = 1:numGeometries
                     try % Start try-catch for patch
                         verts_k = allVertices{k}; faces_k = allFaces{k}; color_k = allColors{k}; opacity_k = allOpacities{k};
                         if ~isempty(faces_k) && ~isempty(verts_k)
                             num_verts = size(verts_k, 1); min_face_idx = min(faces_k(:)); max_face_idx = max(faces_k(:)); is_int = all(mod(faces_k(:), 1) == 0);
                             if max_face_idx > num_verts, error('Max face index (%d) exceeds vertex count (%d)!', max_face_idx, num_verts); end
                             if min_face_idx < 1, error('Min face index (%d) is less than 1!', min_face_idx); end
                             if ~is_int, error('Face indices are not all integers!'); end
                         elseif isempty(faces_k) && ~isempty(verts_k), continue;
                         elseif isempty(verts_k), continue;
                         end
                         if ~isa(faces_k, 'int32') && ~isempty(faces_k), faces_k = int32(faces_k); end
                         patch(ax, 'Faces', faces_k, 'Vertices', verts_k, 'FaceColor', color_k, 'FaceAlpha', opacity_k, 'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, 'SpecularStrength', 0.9, 'SpecularExponent', 25, 'BackFaceLighting', 'reverselit');
                     catch ME_patch, fprintf('    !! ERROR inside patch command (k=%d): %s\n', k, ME_patch.message); end
                 end; % End for k
                 hold(ax, 'off'); camlight(ax, 'headlight'); material(ax, 'dull'); axis(ax, 'image'); view(ax, views{v, 1}(1), views{v, 1}(2)); if config.showTitle, title(ax, views{v, 2}); end;
                 isOrthoView = (v <= 3); if isOrthoView, xlim(ax, commonXLim); ylim(ax, commonYLim); zlim(ax, commonZLim); else axis(ax, 'tight'); end; axis(ax, 'off');
             end % End for v
        else % Single View
             fprintf('  Plotting single view for %d geometries...\n', numGeometries);
             % For single view, use single axes
             ax = axes(figHandle);
             hold(ax, 'on'); axis(ax, 'equal');
             for k = 1:numGeometries
                 try % Start try-catch for patch
                     verts_k = allVertices{k}; faces_k = allFaces{k}; color_k = allColors{k}; opacity_k = allOpacities{k};
                     if ~isempty(faces_k) && ~isempty(verts_k)
                         num_verts = size(verts_k, 1); min_face_idx = min(faces_k(:)); max_face_idx = max(faces_k(:)); is_int = all(mod(faces_k(:), 1) == 0);
                         if max_face_idx > num_verts, error('Max face index (%d) exceeds vertex count (%d)!', max_face_idx, num_verts); end
                         if min_face_idx < 1, error('Min face index (%d) is less than 1!', min_face_idx); end
                         if ~is_int, error('Face indices are not all integers!'); end
                     elseif isempty(faces_k) && ~isempty(verts_k), continue;
                     elseif isempty(verts_k), continue;
                     end
                     if ~isa(faces_k, 'int32') && ~isempty(faces_k), faces_k = int32(faces_k); end
                     patch(ax, 'Faces', faces_k, 'Vertices', verts_k, 'FaceColor', color_k, 'FaceAlpha', opacity_k, 'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, 'SpecularStrength', 0.9, 'SpecularExponent', 25, 'BackFaceLighting', 'reverselit');
                 catch ME_patch, fprintf('    !! ERROR inside patch command (k=%d): %s\n', k, ME_patch.message); end
             end; % End for k
             hold(ax, 'off');
             camlight(ax, 'headlight'); material(ax, 'dull'); axis(ax, 'image'); axis(ax, 'tight');
             viewTitle = ''; if isnumeric(config.singleViewSetting) && numel(config.singleViewSetting) == 2, view(ax, config.singleViewSetting(1), config.singleViewSetting(2)); viewTitle = sprintf('View [%.0f, %.0f]', config.singleViewSetting(1), config.singleViewSetting(2)); elseif isequal(config.singleViewSetting, 3) || (ischar(config.singleViewSetting) && any(strcmpi(config.singleViewSetting,{'iso','isometric'}))), view(ax, 3); viewTitle = 'Isometric View'; else, warning('plotAndSaveGroupGeometry:InvalidViewSetting','Invalid singleViewSetting value. Using default.'); view(ax, 3); viewTitle = 'Default 3D View'; end;
             if config.showTitle, try groupDisplayName = get_param(groupPath, 'Name'); catch; groupDisplayName = strrep(groupPath,'_','\_'); end; title(ax, {sprintf('Target: %s', groupDisplayName); sprintf('%d Solids', numGeometries); viewTitle}, 'Interpreter', 'none'); end;
             if config.showSingleViewAxis, grid(ax, 'on'); xlabel(ax, 'X'); ylabel(ax, 'Y'); zlabel(ax, 'Z'); axis(ax, 'on'); axis(ax,'image'); axis(ax,'tight'); else axis(ax, 'off'); end
        end % End if config.generateMultiView

        % --- Prepare Figure for Printing ---
         figHandle.PaperUnits = 'inches';
         figHandle.PaperPosition = [0 0 targetWidthInches targetHeightInches];
         figHandle.PaperPositionMode = 'manual';
         % <<< Set background explicitly to white >>>
         set(figHandle, 'Color', 'white');
         % <<< Restore InvertHardcopy for print command >>>
         % set(figHandle, 'InvertHardcopy', 'on');

         finalOutputNameBase = outputNameBase; % Use name passed in (already has _4V if needed)

        % --- Saving using PRINT command ---
        imageFileName = fullfile(config.outputDir, [finalOutputNameBase '.' config.imageFormat]);
        printCmdStr = sprintf('-r%d', config.exportResolution);
        printDevice = ['-d' config.imageFormat];
        fprintf('  Saving group to %s using print command...\n', imageFileName);
        print(figHandle, printDevice, printCmdStr, imageFileName); % Use print again
        fprintf('  Saved group image: %s\n', imageFileName);
        status = true; % Saved successfully

        % --- Verify Dimensions ---
         pause(0.1); try imgInfo = imfinfo(imageFileName); if numel(imgInfo) > 1, imgInfo = imgInfo(1); end; actualWidth = imgInfo.Width; actualHeight = imgInfo.Height; dpiX = []; dpiY = []; if isfield(imgInfo,'XResolution'), dpiX = imgInfo.XResolution; end; if isfield(imgInfo,'YResolution'), dpiY = imgInfo.YResolution; end; if actualWidth ~= targetW || actualHeight ~= targetH, fprintf('  ** WARNING: Dimension mismatch! Expected [%d x %d], Actual [%d x %d]. File: %s\n', targetW, targetH, actualWidth, actualHeight, imageFileName); else fprintf('  Dimensions verified: [%d x %d].\n', actualWidth, actualHeight); end; if ~isempty(dpiX) && ~isempty(dpiY), fprintf('  Resolution info found in file: X=%d, Y=%d DPI.\n', dpiX, dpiY); elseif ~isempty(dpiX), fprintf('  Resolution info found in file: X=%d DPI (Y missing).\n', dpiX); else fprintf('  Resolution info not found or incomplete in file.\n'); end; catch ME_info, fprintf('  ** WARNING: Could not verify dimensions/DPI for %s. Error: %s\n', imageFileName, ME_info.message); end

    catch ME_plotSave
        fprintf('  !! ERROR during plotting/saving group %s: %s\n', outputNameBase, ME_plotSave.message);
         fprintf('     Stack trace:\n'); for k_plot_err=1:length(ME_plotSave.stack), fprintf('       File: %s, Name: %s, Line: %d\n', ME_plotSave.stack(k_plot_err).file, ME_plotSave.stack(k_plot_err).name, ME_plotSave.stack(k_plot_err).line); end
         status = false; imageFileName = '';
         if ~isempty(figHandle) && isgraphics(figHandle), close(figHandle); figHandleOut = []; end
    end

    % --- Cleanup / Figure Handling ---
     if ~isempty(figHandle) && isgraphics(figHandle)
        if ~config.keepFiguresOpen
            close(figHandle); figHandleOut = [];
        else
            figHandle.Visible = 'on'; figHandleOut = figHandle; fprintf('  Figure kept open: %s\n', figHandle.Name);
        end
     end

end % END FUNCTION plotAndSaveGroupGeometry
