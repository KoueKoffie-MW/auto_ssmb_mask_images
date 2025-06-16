function [targetW, targetH] = calculateTargetSize(elementPath, config)
% Calculates target image width and height in pixels based on element's size.
% elementPath can be a block or a subsystem path (expected to be within a loaded model).

    % Defaults from config
    targetW = config.defaultFigureWidth;
    targetH = config.defaultFigureHeight;

    if config.useDynamicFigureSize
        try
             % <<< MODIFIED ROOT CHECK >>>
             % Determine the root model the element belongs to directly from the element path
             modelRootOfElement = bdroot(elementPath);
             if isempty(modelRootOfElement)
                 % This should ideally not happen if elementPath is valid and loaded
                 error('Could not determine root model for element: %s', elementPath);
             end
             isRoot = strcmp(elementPath, modelRootOfElement);
             % <<< END MODIFIED ROOT CHECK >>>

             if ~isRoot
                fprintf('  Calculating dynamic size based on element: %s\n', elementPath);
                elementPosition = get_param(elementPath, 'Position');
                w_raw = elementPosition(3) - elementPosition(1);
                h_raw = elementPosition(4) - elementPosition(2);

                if w_raw > 0 && h_raw > 0
                     w = w_raw;
                     h = h_raw;
                     fprintf('    Element size (pixels): [%.0f x %.0f]\n', w, h);

                     % --- Apply scaling and clamping logic ---
                     % Use scalar min/max for simplicity, adjust if config fields are vectors
                     minSize = config.minFigureSize(1); % Assuming scalar or take first element
                     maxSize = config.maxFigureSize(1); % Assuming scalar or take first element
                     scaleFactor = 1.0;

                     % Scale down if too large (maintaining aspect ratio)
                     if w > maxSize || h > maxSize
                         scaleFactor = maxSize / max(w, h);
                         fprintf('    Scaling down (factor %.3f) to fit max size (%.0f).\n', scaleFactor, maxSize);
                         w = w * scaleFactor;
                         h = h * scaleFactor;
                     end

                     % Scale up if too small (maintaining aspect ratio)
                     if w < minSize || h < minSize
                         scaleFactor = minSize / min(w, h);
                         fprintf('    Scaling up (factor %.3f) to meet min size (%.0f).\n', scaleFactor, minSize);
                         w = w * scaleFactor;
                         h = h * scaleFactor;

                         % Re-clamp to max size after scaling up, just in case
                         if w > maxSize || h > maxSize
                             scaleFactor = maxSize / max(w, h);
                             fprintf('    Re-scaling down (factor %.3f) after up-scaling to fit max size.\n', scaleFactor);
                             w = w * scaleFactor;
                             h = h * scaleFactor;
                         end
                     end
                     % --- End scaling/clamping logic ---

                     targetW = round(w);
                     targetH = round(h);

                else
                    elementName = get_param(elementPath,'Name'); % Get name for message
                    fprintf('  Warn: Invalid element size detected [%.1f x %.1f] for %s. Using default.\n', w_raw, h_raw, elementName);
                    % Keep default values assigned at start
                end
             else
                  fprintf('  Info: Element is model root (%s). Using default size [%d x %d]\n', elementPath, targetW, targetH);
             end
        catch ME_size
             fprintf('  Warn: Error getting element size or calculating dynamic size for %s. Using default. Error: %s\n', elementPath, ME_size.message);
             targetW = config.defaultFigureWidth; % Ensure defaults on error
             targetH = config.defaultFigureHeight;
        end
    else
         fprintf('  Info: Using fixed figure size: [%d x %d]\n', targetW, targetH);
    end
end