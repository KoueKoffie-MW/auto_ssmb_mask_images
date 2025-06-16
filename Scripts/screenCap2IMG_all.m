% Kry die Java Grafiese Omgewing
ge = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment();

% Kry al die skermtoestelle (monitors)
gds = ge.getScreenDevices();

% Begin met 'n leë reghoek
virtualBounds = java.awt.Rectangle();

% Loop deur elke monitor en voeg sy grense by die totale virtuele grense
for i = 1:numel(gds)
    bounds = gds(i).getDefaultConfiguration().getBounds();
    virtualBounds = virtualBounds.union(bounds);
end

% --- Nou kan jy hierdie 'virtualBounds' gebruik in die Robot ---

% Skep 'n Java Robot objek
robot = java.awt.Robot();

% Gebruik die berekende virtuele grense vir die skermskoot
capture = robot.createScreenCapture(virtualBounds);

% --- Die res van die kode bly dieselfde ---

% Omskep die Java beeld na 'n MATLAB RGB beeld matriks
breedte = capture.getWidth();
hoogte = capture.getHeight();
rgb_pixels = typecast(capture.getRGB(0, 0, breedte, hoogte, [], 0, breedte), 'uint8');
beeld_data = zeros(hoogte, breedte, 3, 'uint8');
beeld_data(:,:,1) = reshape(rgb_pixels(3:4:end), breedte, [])'; % Rooi
beeld_data(:,:,2) = reshape(rgb_pixels(2:4:end), breedte, [])'; % Groen
beeld_data(:,:,3) = reshape(rgb_pixels(1:4:end), breedte, [])'; % Blou

% Wys of stoor die beeld (wys dalk 'n baie groot beeld!)
figure;
imshow(beeld_data);
title('Volledige Virtuele Skerm (Alle Monitors)');

% Stoor die beeld
imwrite(beeld_data, 'my_multi_screen_capture.png');

% Druk die grootte van die vasgevange area uit
fprintf('Vasgevang area: %d x %d pixels (begin by [%d, %d])\n', ...
        virtualBounds.width, virtualBounds.height, ...
        virtualBounds.x, virtualBounds.y);