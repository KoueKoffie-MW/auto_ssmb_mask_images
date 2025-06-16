% Skep 'n Java Robot objek
robot = java.awt.Robot();

% Spesifiseer die area om vas te vang: [links, bo, wydte, hoogte] in pixels
% Byvoorbeeld, 'n 400x400 area vanaf die boonste linkerhoek (0,0)
posisie = [0 0 400 400];
reghoek = java.awt.Rectangle(posisie(1), posisie(2), posisie(3), posisie(4));

% Neem die skermskoot
capture = robot.createScreenCapture(reghoek);

% Omskep die Java beeld na 'n MATLAB RGB beeld matriks
breedte = capture.getWidth();
hoogte = capture.getHeight();
rgb_pixels = typecast(capture.getRGB(0, 0, breedte, hoogte, [], 0, breedte), 'uint8');
beeld_data = zeros(hoogte, breedte, 3, 'uint8');
beeld_data(:,:,1) = reshape(rgb_pixels(3:4:end), breedte, [])'; % Rooi
beeld_data(:,:,2) = reshape(rgb_pixels(2:4:end), breedte, [])'; % Groen
beeld_data(:,:,3) = reshape(rgb_pixels(1:4:end), breedte, [])'; % Blou

% Wys of stoor die beeld
imshow(beeld_data);
imwrite(beeld_data, 'my_screen_region.png');