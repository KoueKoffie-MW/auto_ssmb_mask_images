roi = [100, 200, 400, 300]; % [links, bo, breedte, hoogte]
[img, msg] = captureScreenWinPS(roi);
if ~isempty(img)
    figure;
    imshow(img);
    imwrite(img, 'my_screen_region.png');
    title(sprintf('Area Vasgevang [L:%d, T:%d, W:%d, H:%d] (PowerShell Metode)', roi));
else
    disp(['Foutboodskap: ', msg]);
end