function [targetW, targetH] = calculateTargetSize(elementPath, config)
% Calculates target image width and height in pixels based on element's parent.
% elementPath can be a block or a subsystem path.

    targetW = config.defaultFigureWidth;
    targetH = config.defaultFigureHeight;

    if config.useDynamicFigureSize
        try
             % For dynamic size, we base it on the size of the container element itself
             % (if it's a subsystem) or its parent (if it's a block at the root level?)
             % Let's consistently use the size of the *container* being visualized.
             % If elementPath is bdroot, use default. Otherwise get element size.
             isRoot = strcmp(elementPath, bdroot(config.modelName));

             if ~isRoot
                elementPosition = get_param(elementPath, 'Position');
                w_raw = elementPosition(3) - elementPosition(1);
                h_raw = elementPosition(4) - elementPosition(2);

                if w_raw > 0 && h_raw > 0
                     w = w_raw; h = h_raw;
                     fprintf('  Info: Using element "%s" size [%.0f x %.0f] for dynamic sizing.\n', get_param(elementPath,'Name'), w, h);
                else
                    fprintf('  Warn: Invalid element size detected [%.1f x %.1f] for %s. Using default.\n', w_raw, h_raw, elementPath);
                    w = config.defaultFigureWidth; h = config.defaultFigureHeight;
                end

                % Apply scaling and clamping logic (same as before)
                aspectRatio = w / h; scaleFactor = 1.0;
                if w > config.maxFigureSize || h > config.maxFigureSize, if aspectRatio >= 1, scaleFactor = config.maxFigureSize / w; else scaleFactor = config.maxFigureSize / h; end; end
                if w * scaleFactor < config.minFigureSize || h * scaleFactor < config.minFigureSize, if w * scaleFactor < config.minFigureSize && h * scaleFactor < config.minFigureSize, if aspectRatio >= 1, scaleFactor = config.minFigureSize / h; else scaleFactor = config.minFigureSize / w; end; elseif w * scaleFactor < config.minFigureSize, scaleFactor = config.minFigureSize / w; else scaleFactor = config.minFigureSize / h; end; end
                w = w * scaleFactor; h = h * scaleFactor;
                if w > config.maxFigureSize || h > config.maxFigureSize, if aspectRatio >= 1, scaleFactor = config.maxFigureSize / w; else scaleFactor = config.maxFigureSize / h; end; w = w * scaleFactor; h = h * scaleFactor; end
                targetW = round(w); targetH = round(h);

             else
                  fprintf('  Info: Element is model root. Using default size [%d x %d]\n', targetW, targetH);
             end
        catch ME_size
             fprintf('  Warn: Error getting element size for %s. Using default. Error: %s\n', elementPath, ME_size.message);
             targetW = config.defaultFigureWidth; % Ensure defaults on error
             targetH = config.defaultFigureHeight;
        end
    else
         fprintf('  Info: Using fixed figure size: [%d x %d]\n', targetW, targetH);
    end

end