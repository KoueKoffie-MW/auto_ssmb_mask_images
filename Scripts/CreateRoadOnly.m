load('Scene_CRGplat.mat')
load('Scene_Skidpad.mat')

[hPatch, road, figHandle, axHandle] = createRoadSurfacePatch(Scene_Skidpad.centerline, Scene_Skidpad.w, 'CurbSectionLength', 1.5);
[hPatch2, road2, figHandle2, axHandle2] = createRoadSurfacePatch(Scene_CRGplat.centerline, Scene_CRGplat.width, 'CurbSectionLength', 1.5);

