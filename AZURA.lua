
local startup = { Status = 'waiting' }
shared.azuraStartup = startup

local assetsOK, EmbeddedAssets = pcall(function()
    local source = game:HttpGet('https://raw.githubusercontent.com/Noveign/AZURA/main/EmbeddedAssets.generated.lua', true)
    local chunk, reason = loadstring(source)
    if not chunk then
        error(reason, 0)
    end
    return chunk()
end)

if not assetsOK then
    startup.Status = 'Asset loading failed'
    startup.Error = tostring(EmbeddedAssets)
    return
end

if type(EmbeddedAssets) ~= 'table'
    or type(EmbeddedAssets.silk) ~= 'function'
    or type(EmbeddedAssets.grid) ~= 'function'
    or type(EmbeddedAssets.cape) ~= 'function'
    or type(EmbeddedAssets.branding) ~= 'function' then
    startup.Status = 'Invalid assets'
    return
end

local vape, fsf, thefunny
local function initializeDependency()
    local function valid(api)
        return type(api) == 'table'
            and type(api.modules) == 'table'
            and type(api.module) == 'function'
            and type(api.option) == 'function'
            and type(api.get) == 'function'
    end

    local deadline = os.clock() + 30
    repeat
        vape, fsf = shared.vape, shared.vapeuniversal
        if vape and fsf and fsf.Ready and not fsf.Destroyed and type(fsf.CreateModule) == 'function' and not vape.Init then
            break
        end
        if os.clock() >= deadline then
            return nil, 'FSF not ready'
        end
        task.wait(0.1)
    until false

    if valid(shared.thefunny) then
        startup.Dependency = 'existing'
        return shared.thefunny
    end

    local api = { modules = {} }

    function api.module(category, config)
        assert(type(config) == 'table' and config.Name, 'Missing module name')
        if (fsf.Modules and fsf.Modules[config.Name]) or (vape.Modules and vape.Modules[config.Name]) then
            return nil, 'module already exists'
        end
        local ok, module, maid = pcall(fsf.CreateModule, fsf, category, config)
        if not ok then
            return nil, module
        end
        api.modules[config.Name] = module
        return module, maid
    end

    function api.option(module, kind, config)
        local create = module and module['Create' .. kind]
        assert(type(create) == 'function', 'Invalid option')
        return create(module, config)
    end

    function api.connect(maid, signal, callback)
        return maid:Give(signal:Connect(callback))
    end

    function api.get(name)
        return api.modules[name] or (fsf.Modules and fsf.Modules[name])
    end

    function api.notify(message, duration, kind)
        return vape:CreateNotification('thefunny', tostring(message), duration or 4, kind or 'info')
    end

    shared.thefunny = api
    local function release()
        if shared.thefunny == api then
            table.clear(api.modules)
            shared.thefunny = nil
        end
    end

    local registered, reason = pcall(vape.Clean, vape, release)
    if not registered then
        startup.DependencyCleanupError = tostring(reason)
    end
    if shared.vape ~= vape or shared.vapeuniversal ~= fsf or fsf.Destroyed then
        release()
        return nil, 'FSF unloaded during startup'
    end
    if not valid(shared.thefunny) then
        return nil, 'VapeTikiMod API unavailable after initialization'
    end

    if shared.thefunny == api then
        shared.__AZURAOwnedApplier = { Vape = vape, FSF = fsf, Api = api, Release = release }
        startup.Dependency = 'embedded'
    else
        startup.Dependency = 'existing'
    end
    return shared.thefunny
end

do
    local ok, api, reason = pcall(initializeDependency)
    if not ok or not api then
        startup.Status = 'Dependency initialization failed'
        startup.Error = tostring(ok and reason or api)
        if vape and type(vape.CreateNotification) == 'function' then
            pcall(vape.CreateNotification, vape, 'AZURA', 'VapeTikiMod failed to load', 5, 'alert')
        end
        return
    end
    thefunny = api
end
startup.Status = 'initializing'
local names = {
    'Skybox',
    'ShotPowerMultiplier',
    'RecoveryMultiplier',
    'NoSlow',
    'InventoryMenu',
    'PartialDisabler',
    'NoShotRestrictions',
    'AntiTackle',
    'MultiTouch',
    'AzuraLighting'
}
local function ownedModules(previous)
    local owned = {}
    if type(previous.OwnedModules) == 'table' then
        for name, entry in pairs(previous.OwnedModules) do
            owned[name] = entry
        end
    else
        for _, name in ipairs(names) do
            local module = previous[name] or (name == 'InventoryMenu' and previous.Inventory)
            if type(module) == 'table' then
                owned[name] = { Module = module }
            end
        end
    end
    return owned
end

local function removeOwned(owner, owned)
    local oldVape, oldFSF = owner.Vape, owner.FSF
    local oldFunny = owner.Applier or thefunny
    local life = shared.__FSFLifecycle
    local manager = oldFSF and oldFSF.VapeFSFConfig
    local failures = {}
    local function attempt(label, fn)
        local ok, err = pcall(fn)
        if not ok then
            failures[#failures + 1] = label .. ': ' .. tostring(err)
        end
    end

    local function clearExact(registry, name, module)
        if type(registry) == 'table' and registry[name] == module then
            registry[name] = nil
        end
    end
    for name, entry in pairs(owned) do
        local module = entry.Module
        if type(module) == 'table' then
            local native = oldVape and oldVape.Modules
            local fsfModules = oldFSF and oldFSF.Modules
            local nativeOwned = type(native) == 'table' and native[name] == module
            local fsfOwned = type(fsfModules) == 'table' and fsfModules[name] == module
            local row, children = module.Object, module.Children
            if oldVape == shared.vape and oldFSF == shared.vapeuniversal and type(life) == 'table' and type(life.Records) == 'table' then
                for i = #life.Records, 1, -1 do
                    local record = life.Records[i]
                    if record.Module == module then
                        if not life.Closed and type(life.Stop) == 'function' then
                            attempt(name .. ' lifecycle', function()
                                life.Stop(record, true)
                            end)
                        end
                        record.Module = nil
                        table.remove(life.Records, i)
                    end
                end
            end
            if module.Enabled and type(module.Toggle) == 'function' then
                attempt(name .. ' disable', function()
                    module:Toggle()
                end)
            end
            if entry.Maid and type(entry.Maid.Destroy) == 'function' then
                attempt(name .. ' maid', function()
                    entry.Maid:Destroy()
                end)
            end
            if nativeOwned and native[name] == module and type(oldVape.Remove) == 'function' then
                local ok = pcall(oldVape.Remove, oldVape, name)
                if not ok then
                    for _, obj in ipairs({ row or false, children or false }) do
                        if typeof(obj) == 'Instance' then
                            attempt(name .. ' GUI', function()
                                obj:Destroy()
                            end)
                        end
                    end
                end
            elseif nativeOwned or fsfOwned then
                for _, obj in ipairs({ row or false, children or false }) do
                    if typeof(obj) == 'Instance' then
                        attempt(name .. ' GUI', function()
                            obj:Destroy()
                        end)
                    end
                end
            end
            if nativeOwned or fsfOwned then
                for _, obj in ipairs({ row or false, children or false }) do
                    if typeof(obj) == 'Instance' then
                        attempt(name .. ' leftover GUI', function()
                            if obj.Parent then
                                obj:Destroy()
                            end
                        end)
                    end
                end
            end
            clearExact(native, name, module)
            clearExact(fsfModules, name, module)
            clearExact(oldFunny and oldFunny.modules, name, module)
            clearExact(oldFSF and oldFSF.CustomModuleNames, name, module)
            if oldFSF and type(oldFSF.CustomModuleObjects) == 'table' then
                oldFSF.CustomModuleObjects[module] = nil
            end
            if type(manager) == 'table' and type(manager.Modules) == 'table' and manager.Modules[name] == module then
                manager.Modules[name] = nil
                if type(manager.Options) == 'table' then
                    manager.Options[name] = nil
                end
                if type(manager.Wrapped) == 'table' then
                    manager.Wrapped[module] = nil
                end
            end
        end
    end
    if oldVape == shared.vape and type(oldVape.UpdateTextGUI) == 'function' then
        pcall(oldVape.UpdateTextGUI, oldVape)
    end
    return #failures == 0, table.concat(failures, '; ')
end
local ConfigCodec = {}
do
    local function escapeKey(value)
        return tostring(value):gsub('%%', '%%25'):gsub('/', '%%2F')
    end

    function ConfigCodec.records()
        local records, seen = {}, {}
        local function add(prefix, registry, category)
            if type(registry) ~= 'table' then
                return
            end
            for key, object in pairs(registry) do
                if type(object) == 'table' and not seen[object] then
                    local name = type(key) == 'string' and key or object.Name
                    if type(name) == 'string' and type(object.Options) == 'table' and not records[prefix .. '/' .. escapeKey(name)] then
                        seen[object] = true
                        records[prefix .. '/' .. escapeKey(name)] = {
                            Object = object, Category = category, Name = name,
                        }
                    end
                end
            end
        end
        add('module', vape.Modules, false)
        add('legit', vape.Legit and vape.Legit.Modules, false)
        add('module', fsf.Modules, false)
        add('module', fsf.CustomModuleNames, false)
        add('category', vape.Categories, true)
        return records
    end

    function ConfigCodec.options(object)
        local result, seen, groups = {}, {}, {}
        local function walk(options, prefix)
            if type(options) ~= 'table' or groups[options] then
                return
            end
            groups[options] = true
            for key, item in pairs(options) do
                if type(item) ~= 'table' then
                    continue
                end
                local option = type(item.Option) == 'table' and item.Option or item
                local name = option.Name or item.Name or key
                if type(name) ~= 'string' then
                    continue
                end
                local path = prefix .. escapeKey(name)
                if option.Type == 'SettingsGroup' then
                    walk(option.Children, path .. '/')
                elseif not seen[option] and type(option.Save) == 'function' and type(option.Load) == 'function' then
                    seen[option] = true
                    result[path] = { Object = option, Name = name, Key = key }
                end
            end
        end
        walk(object.Options, '')
        return result
    end

    function ConfigCodec.capture(prior, failed)
        local http = game:GetService('HttpService')
        local result = type(prior) == 'table' and table.clone(prior) or {}
        local errors = 0
        result['legit/Cape'] = nil
        for key, record in pairs(ConfigCodec.records()) do
            if key == 'legit/Cape' then
                continue
            end
            local object = record.Object
            local old = type(result[key]) == 'table' and result[key] or {}
            local entry = table.clone(old)
            entry.Options = type(old.Options) == 'table' and table.clone(old.Options) or {}
            if not record.Category and type(object.Enabled) == 'boolean' then
                entry.Enabled = object.Enabled
            elseif record.Category and type(object.Button) == 'table' and type(object.Button.Enabled) == 'boolean' then
                entry.Enabled = object.Button.Enabled
            end
            if type(object.Bind) == 'table' and type(object.SetBind) == 'function' then
                local bind = object.Bind
                if bind.Button and typeof(bind.Button) == 'Instance' then
                    entry.Bind = {
                        Mobile = true,
                        X = bind.Button.Position.X.Offset,
                        Y = bind.Button.Position.Y.Offset
                    }
                else
                    local plain = {}
                    for _, value in ipairs(bind) do
                        if type(value) == 'string' then
                            plain[#plain + 1] = value
                        end
                    end
                    entry.Bind = plain
                end
            end
            if record.Category then
                if type(object.Pinned) == 'boolean' then
                    entry.Pinned = object.Pinned
                end
                if type(object.Expanded) == 'boolean' then
                    entry.Expanded = object.Expanded
                end
                if typeof(object.Object) == 'Instance' and object.Object:IsA('GuiObject') then
                    local p = object.Object.Position
                    entry.Position = { p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset }
                end
                if type(object.List) == 'table' then
                    entry.List = object.List
                end
                if type(object.ListEnabled) == 'table' then
                    entry.ListEnabled = object.ListEnabled
                end
            end
            for path, info in pairs(ConfigCodec.options(object)) do
                if key == 'legit/Cape' and info.Name == 'Texture' then
                    entry.Options[path] = nil
                    continue
                end
                if failed and failed[key .. '/' .. path] then
                    continue
                end
                local ok, value = pcall(function()
                    local output = {}
                    info.Object:Save(output)
                    local data = output[info.Name] or output[info.Key]
                    if data == nil then
                        local first, only = next(output)
                        if first ~= nil and next(output, first) == nil then
                            data = only
                        end
                    end
                    return data
                end)
                if ok and value ~= nil then
                    entry.Options[path] = value
                elseif not ok then
                    errors += 1
                end
            end
            local ok, clean = pcall(function()
                return http:JSONDecode(http:JSONEncode(entry))
            end)
            if ok and type(clean) == 'table' then
                result[key] = clean
            else
                errors += 1
            end
        end
        return result, errors
    end

    function ConfigCodec.restore(snapshot, report, owned)
        local records = ConfigCodec.records()
        local allowed = {}
        for _, entry in pairs(owned or {}) do
            if type(entry) == 'table' and type(entry.Module) == 'table' then
                allowed[entry.Module] = true
            end
        end
        for key, record in pairs(records) do
            if not allowed[record.Object] then
                records[key] = nil
            end
        end
        local function attempt(label, fn)
            local ok, err = pcall(fn)
            if not ok then
                report.Errors[#report.Errors + 1] = label .. ': ' .. tostring(err)
                report.Failed[label] = true
            end
            return ok
        end
        for key, record in pairs(records) do
            local saved = snapshot[key]
            if type(saved) ~= 'table' then
                continue
            end
            local object = record.Object
            local options = ConfigCodec.options(object)
            if type(saved.Options) == 'table' then
                for path, value in pairs(saved.Options) do
                    local info = options[path]
                    if info and not (key == 'legit/Cape' and info.Name == 'Texture') and type(value) == 'table' then
                        attempt(key .. '/' .. path, function()
                            info.Object:Load(value)
                        end)
                    end
                end
            end
            if type(saved.Bind) == 'table' and type(object.SetBind) == 'function' then
                attempt(key .. '/Bind', function()
                    object:SetBind(saved.Bind)
                end)
            end
            if record.Category then
                for field, method in pairs({ Pinned = 'Pin', Expanded = 'Expand' }) do
                    if type(saved[field]) == 'boolean' and object[field] ~= saved[field] and type(object[method]) == 'function' then
                        attempt(key .. '/' .. field, function()
                            object[method](object)
                        end)
                    end
                end
                if type(saved.Position) == 'table' and #saved.Position == 4 and typeof(object.Object) == 'Instance' then
                    attempt(key .. '/Position', function()
                        object.Object.Position = UDim2.new(table.unpack(saved.Position))
                    end)
                end
                if type(saved.List) == 'table' and type(object.List) == 'table' and type(object.ChangeValue) == 'function' then
                    attempt(key .. '/List', function()
                        object.List = saved.List
                        object.ListEnabled = type(saved.ListEnabled) == 'table' and saved.ListEnabled or {}
                        object:ChangeValue()
                    end)
                end
            end
        end
        for key, record in pairs(records) do
            local saved = snapshot[key]
            if type(saved) ~= 'table' or type(saved.Enabled) ~= 'boolean' then
                continue
            end
            local object = record.Category and record.Object.Button or record.Object
            if type(object) == 'table' and type(object.Enabled) == 'boolean' and type(object.Toggle) == 'function' and object.Enabled ~= saved.Enabled then
                attempt(key .. '/Enabled', function()
                    object:Toggle()
                end)
            end
        end
    end

    function ConfigCodec.equal(a, b)
        if a == b then
            return true
        end
        if type(a) ~= 'table' or type(b) ~= 'table' then
            return false
        end
        for key, value in pairs(a) do
            if not ConfigCodec.equal(value, b[key]) then
                return false
            end
        end
        for key in pairs(b) do
            if a[key] == nil then
                return false
            end
        end
        return true
    end
end

local migrationSnapshot
local previous = shared.azuraCosmetics
if type(previous) == 'table' then
    if previous.Vape == vape and previous.FSF == fsf then
        local ok, snapshot = pcall(ConfigCodec.capture)
        if ok then
            migrationSnapshot = snapshot
        end
    end
    if previous.Initializing or previous.Cleaning or type(previous.Cleanup) ~= 'function' then
        startup.Status = 'Previous AZURA session is busy'
        return
    end
    if type(previous.ReloadVersion) == 'number' and previous.ReloadVersion >= 14 then
        local ok, cleaned = pcall(previous.Cleanup)
        if not ok or cleaned == false then
            startup.Status = 'Previous AZURA cleanup failed'
            return
        end
    else
        local owned = ownedModules(previous)
        local cleaned = pcall(previous.Cleanup)
        if not cleaned then
            return
        end
        local ok, removed = pcall(removeOwned, previous, owned)
        if not ok or not removed then
            return
        end
    end
    if shared.azuraCosmetics == previous then
        startup.Status = 'Previous AZURA session remains active'
        return
    end
end

local Run = game:GetService('RunService')
local state = {
    Vape = vape,
    FSF = fsf,
    Applier = thefunny,
    ReloadVersion = 41,
    Initializing = true,
    Status = 'initializing',
    GalaxyPanels = 0,
    OwnedModules = {}
}
shared.azuraCosmetics = state
local globalUndo = {}
local function trackModule(name, module, maid)
    state.OwnedModules[name] = { Module = module, Maid = maid }
end

local function undo(fn)
    globalUndo[#globalUndo + 1] = fn
end

local function disconnectAll(list)
    for _, connection in ipairs(list) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    table.clear(list)
end

local function alive()
    return not state.Cleaning and not state.CoreUninjecting and not state.Disposed and shared.azuraCosmetics == state and shared.vape == vape and shared.vapeuniversal == fsf and not fsf.Destroyed
end

local function decodeAzuraImage(encoded)
    assert(type(encoded) == 'string', 'Invalid image data')
    local decoder = base64decode
    if type(decoder) ~= 'function' and type(crypt) == 'table' then
        decoder = crypt.base64decode or (type(crypt.base64) == 'table' and crypt.base64.decode)
    end
    if type(decoder) == 'function' then
        local ok, bytes = pcall(decoder, encoded)
        if ok and type(bytes) == 'string' and bytes:sub(1, 8) == '\137PNG\r\n\26\n' then
            return bytes
        end
    end
    local alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
    local lookup = {}
    for index = 1, #alphabet do
        lookup[alphabet:byte(index)] = index - 1
    end
    local output = {}
    local accumulator, bits = 0, 0
    for index = 1, #encoded do
        local value = lookup[encoded:byte(index)]
        if value ~= nil then
            accumulator = accumulator * 64 + value
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local power = 2 ^ bits
                output[#output + 1] = string.char(math.floor(accumulator / power))
                accumulator = accumulator % power
            end
        end
    end
    return table.concat(output)
end

local function loadAzuraImage(name, bytes)
    assert(type(name) == 'string' and name:match('^[%w_%-]+%.png$'), 'Invalid AZURA image name')
    assert(type(bytes) == 'string' and bytes:sub(1, 8) == '\137PNG\r\n\26\n', 'Invalid AZURA image')
    assert(alive(), 'AZURA session inactive')
    local registerImage = getcustomasset or getsynasset
    assert(type(registerImage) == 'function', 'Local image asset API unavailable')
    local errors = {}
    for _, root in ipairs({ 'AZURA_assets', 'newvape/assets/azura' }) do
        local ok, id, path = pcall(function()
            if not isfolder(root) then
                makefolder(root)
            end
            local file = root .. '/AZURA_v37_' .. name
            if not isfile(file) or readfile(file) ~= bytes then
                writefile(file, bytes)
            end
            assert(readfile(file) == bytes, 'AZURA asset verification failed')
            local asset = registerImage(file)
            assert(type(asset) == 'string' and asset ~= '', 'AZURA image unavailable')
            return asset, file
        end)
        if ok then
            return id, path
        end
        errors[#errors + 1] = tostring(id)
    end
    error(table.concat(errors, ' | '), 0)
end

local function getSilkTexture()
    if state.SilkAssetChecked then
        return state.SilkTextureId
    end
    state.SilkAssetChecked = true
    local ok, result = pcall(function()
        return loadAzuraImage('silk.png', decodeAzuraImage(EmbeddedAssets.silk()))
    end)
    if ok then
        state.SilkTextureId = result
    else
        state.SilkAssetError = tostring(result)
    end
    return state.SilkTextureId
end

local function installNotifications()
    local mainWindow = vape.Categories and vape.Categories.Main and vape.Categories.Main.Object
    local root = typeof(vape.gui) == 'Instance' and vape.gui or (typeof(vape.GUI) == 'Instance' and vape.GUI or nil)
    if not root and typeof(mainWindow) == 'Instance' then
        root = mainWindow:FindFirstAncestorOfClass('ScreenGui')
    end
    local folder = root and root:FindFirstChild('Notifications', true)
    assert(folder and (folder:IsA('Folder') or folder:IsA('GuiObject')), 'native notification container unavailable')
    local original = vape.CreateNotification
    assert(type(original) == 'function', 'native notification API unavailable')
    local blue = Color3.fromRGB(75, 155, 255)
    local tweenService = game:GetService('TweenService')
    local textureId = getSilkTexture()
    local records = {}

    local function release(toast, restore)
        local record = records[toast]
        if not record then
            return
        end
        records[toast] = nil
        if record.Tween then
            pcall(function()
                record.Tween:Cancel()
                record.Tween:Destroy()
            end)
        end
        if record.Surface then
            pcall(function()
                record.Surface:Destroy()
            end)
        end
        if restore then
            for i = #record.Properties, 1, -1 do
                local change = record.Properties[i]
                pcall(function()
                    if change.Object.Parent and change.Object[change.Key] == change.Value then
                        change.Object[change.Key] = change.Previous
                    end
                end)
            end
        end
    end

    local function style(toast)
        if not alive() or toast.Parent ~= folder or toast.Name ~= 'Notification' or records[toast] or not toast:IsA('GuiObject') then
            return
        end
        local title = toast:FindFirstChild('Title')
        local bar = toast:FindFirstChild('Progress')
        if not title or not title:IsA('TextLabel') or not bar or not bar:IsA('Frame') then
            return
        end
        local record = { Properties = {} }
        records[toast] = record
        local function set(object, key, value)
            local previous = object[key]
            if previous == value then
                return
            end
            object[key] = value
            record.Properties[#record.Properties + 1] = {
                Object = object,
                Key = key,
                Previous = previous,
                Value = value
            }
        end

        local shadow = toast:FindFirstChild('Icon')
        local icon = shadow and shadow:FindFirstChild('Icon')
        local plain = title.Text:gsub('<[^>]->', '')
        if plain:lower() == 'thefunny' or plain == 'AZURA' then
            set(title, 'Text', 'AZURA')
            set(title, 'TextColor3', blue)
            set(bar, 'BackgroundColor3', blue)
            if icon and icon:IsA('ImageLabel') then
                set(icon, 'ImageColor3', blue)
            end
        end

        for _, name in ipairs({ 'Title', 'Text', 'Icon', 'Progress' }) do
            local child = toast:FindFirstChild(name)
            if child and child:IsA('GuiObject') then
                set(child, 'ZIndex', math.max(child.ZIndex, toast.ZIndex + 1))
                for _, descendant in ipairs(child:GetDescendants()) do
                    if descendant:IsA('GuiObject') then
                        set(descendant, 'ZIndex', math.max(descendant.ZIndex, toast.ZIndex + 1))
                    end
                end
            end
        end

        local surface = Instance.new(textureId and 'ImageLabel' or 'Frame')
        record.Surface = surface
        surface.Name = 'AZURA_Silk'
        surface.Position = UDim2.fromOffset(3, 3)
        surface.Size = UDim2.new(1, -6, 1, -6)
        surface.ZIndex = toast.ZIndex
        surface.BackgroundColor3 = Color3.fromRGB(17, 21, 39)
        surface.BorderSizePixel = 0
        surface.Active = false
        surface.Selectable = false
        pcall(function()
            surface.Interactable = false
        end)
        local corner = Instance.new('UICorner')
        corner.CornerRadius = UDim.new(0, 5)
        corner.Parent = surface

        local animated, goal
        if textureId then
            local width = math.max(toast.Size.X.Offset - 6, 1)
            local height = math.max(toast.Size.Y.Offset - 6, 1)
            local cropWidth = math.clamp(math.floor(width * 2), 320, 824)
            local cropHeight = math.clamp(math.floor(cropWidth * height / width), 1, 480)
            local x = math.floor((1024 - cropWidth) * .2)
            local y = math.floor((640 - cropHeight) * .28)
            surface.Image = textureId
            surface.ImageTransparency = .08
            surface.ImageRectSize = Vector2.new(cropWidth, cropHeight)
            surface.ImageRectOffset = Vector2.new(x, y)
            animated = surface
            goal = {
                ImageRectOffset = Vector2.new(math.min(1024 - cropWidth, x + 120), math.min(640 - cropHeight, y + 50))
            }
        else
            surface.BackgroundColor3 = Color3.new(1, 1, 1)
            local gradient = Instance.new('UIGradient')
            gradient.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(17, 21, 39)),
                ColorSequenceKeypoint.new(.52, Color3.fromRGB(71, 46, 108)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(23, 29, 53))
            })
            gradient.Rotation = 20
            gradient.Offset = Vector2.new(-.3, 0)
            gradient.Parent = surface
            animated = gradient
            goal = { Offset = Vector2.new(.3, 0) }
        end
        surface.Parent = toast
        if state.MotionEnabled ~= false then
            pcall(function()
                record.Tween = tweenService:Create(animated, TweenInfo.new(4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), goal)
                record.Tween:Play()
            end)
        end
    end

    local function safeStyle(toast)
        local ok, err = pcall(style, toast)
        if not ok then
            release(toast, true)
            state.NotificationStyleError = tostring(err)
        end
    end

    local function wrapped(self, title, message, duration, kind, ...)
        if alive() and type(title) == 'string' and title:lower() == 'thefunny' then
            title = 'AZURA'
        end
        return original(self, title, message, duration, kind, ...)
    end

    local connection = folder.DescendantAdded:Connect(function(obj)
        if not alive() then
            return
        end
        local toast = obj
        while toast.Parent and toast.Parent ~= folder do
            toast = toast.Parent
        end
        if toast.Parent == folder and toast.Name == 'Notification' then
            task.defer(safeStyle, toast)
        end
    end)
    local removed = folder.ChildRemoved:Connect(function(toast)
        release(toast, false)
    end)
    undo(function()
        connection:Disconnect()
        removed:Disconnect()
        local active = {}
        for toast in pairs(records) do
            active[#active + 1] = toast
        end
        for _, toast in ipairs(active) do
            release(toast, true)
        end
        if vape.CreateNotification == wrapped then
            vape.CreateNotification = original
        end
    end)
    vape.CreateNotification = wrapped
    for _, toast in ipairs(folder:GetChildren()) do
        safeStyle(toast)
    end
end

local function installThemeLock()
    local theme = vape.GUIColor
    assert(type(theme) == 'table' and type(theme.SetValue) == 'function', 'GUI theme unavailable')
    local original = {
        SetValue = theme.SetValue,
        Toggle = theme.Toggle,
        Load = theme.Load,
        Save = theme.Save
    }
    local hue, sat, val = Color3.fromRGB(153, 121, 237):ToHSV()
    local native = {
        Hue = theme.Hue,
        Sat = theme.Sat,
        Value = theme.Value,
        Notch = theme.Notch,
        CustomColor = theme.CustomColor,
        Rainbow = theme.Rainbow
    }
    local saved = {}
    local savedOK = type(original.Save) == 'function' and pcall(original.Save, theme, saved)
    if not savedOK or next(saved) == nil then
        saved = { ['GUI Theme'] = table.clone(native) }
    end
    local hidden, connections = {}, {}
    local stopped = false
    local function removeRainbowEntry()
        local list = vape.RainbowTable
        if type(list) == 'table' then
            for i = #list, 1, -1 do
                if list[i] == theme then
                    table.remove(list, i)
                end
            end
        end
    end
    local function applyPurple(force)
        if stopped or not alive() then
            return
        end
        removeRainbowEntry()
        theme.Rainbow = false
        if force or theme.Hue ~= hue or theme.Sat ~= sat or theme.Value ~= val or not theme.CustomColor then
            local ok, err = pcall(original.SetValue, theme, hue, sat, val)
            theme.Hue, theme.Sat, theme.Value = hue, sat, val
            theme.Notch, theme.CustomColor = nil, true
            if not ok then
                state.ThemeUpdateError = tostring(err)
            end
        end
    end
    local function lockedSet()
        applyPurple(false)
    end
    local function lockedToggle()
        applyPurple(false)
    end
    local function lockedLoad()
        applyPurple(false)
    end
    local function lockedSave(self, output)
        if stopped and type(original.Save) == 'function' then
            return original.Save(self, output)
        end
        for key, value in pairs(saved) do
            output[key] = type(value) == 'table' and table.clone(value) or value
        end
    end
    local function restore()
        if stopped then
            return
        end
        stopped = true
        disconnectAll(connections)
        if theme.SetValue == lockedSet then theme.SetValue = original.SetValue end
        if theme.Toggle == lockedToggle then theme.Toggle = original.Toggle end
        if theme.Load == lockedLoad then theme.Load = original.Load end
        if theme.Save == lockedSave then theme.Save = original.Save end
        for obj, visible in pairs(hidden) do
            pcall(function()
                if obj.Parent then obj.Visible = visible end
            end)
        end
        table.clear(hidden)
        removeRainbowEntry()
        theme.Rainbow = false
        local gui = vape.gui
        if shared.vape == vape and typeof(gui) == 'Instance' and gui.Parent then
            if native.CustomColor or native.Rainbow or not native.Notch then
                pcall(original.SetValue, theme, native.Hue, native.Sat, native.Value)
            else
                pcall(original.SetValue, theme, nil, nil, nil, native.Notch)
            end
            if native.Rainbow and type(original.Toggle) == 'function' then
                pcall(original.Toggle, theme)
            end
        end
        theme.Hue, theme.Sat, theme.Value = native.Hue, native.Sat, native.Value
        theme.Notch, theme.CustomColor, theme.Rainbow = native.Notch, native.CustomColor, native.Rainbow
        if native.Rainbow and type(vape.RainbowTable) == 'table' and not table.find(vape.RainbowTable, theme) then
            table.insert(vape.RainbowTable, theme)
        end
        if shared.vape == vape and typeof(gui) == 'Instance' and gui.Parent and type(vape.UpdateGUI) == 'function' then
            pcall(vape.UpdateGUI, vape, native.Hue, native.Sat, native.Value, true)
        end
        if state.RestoreTheme == restore then
            state.RestoreTheme = nil
        end
    end
    state.RestoreTheme = restore
    undo(restore)
    if theme.Rainbow and type(original.Toggle) == 'function' then
        local ok, err = pcall(original.Toggle, theme)
        if not ok then state.ThemeRainbowError = tostring(err) end
    end
    applyPurple(true)
    theme.SetValue, theme.Toggle, theme.Load, theme.Save = lockedSet, lockedToggle, lockedLoad, lockedSave
    local slider = theme.Object
    if typeof(slider) == 'Instance' and slider.Parent then
        local parent = slider.Parent
        local prefix = slider.Name
        local function hide(obj)
            if not alive() or stopped or not obj:IsA('GuiObject') or hidden[obj] ~= nil then return end
            if obj ~= slider and obj.Name ~= prefix .. 'Custom color' and obj.Name ~= prefix .. 'Saturation' and obj.Name ~= prefix .. 'Vibrance' then return end
            hidden[obj] = obj.Visible
            obj.Visible = false
            connections[#connections + 1] = obj:GetPropertyChangedSignal('Visible'):Connect(function()
                if alive() and not stopped and obj.Parent and obj.Visible then obj.Visible = false end
            end)
        end
        for _, obj in ipairs(parent:GetChildren()) do hide(obj) end
        connections[#connections + 1] = parent.ChildAdded:Connect(hide)
    end
    state.ThemeLocked = true
end

local function installGalaxy()
    local main = vape.Categories and vape.Categories.Main
    local mainWindow = main and main.Object
    assert(typeof(mainWindow) == 'Instance' and mainWindow:IsA('GuiObject'), 'unsupported Vape GUI layout')
    local clickRoot = mainWindow.Parent
    assert(clickRoot, 'missing Vape click GUI')
    local accent = Color3.fromRGB(153, 121, 237)
    local white = Color3.new(1, 1, 1)
    local TEX_W, TEX_H = 1024, 640
    local grid = EmbeddedAssets.grid()
    local textureId = getSilkTexture()
    local WHITE = Color3.fromRGB(239, 241, 250)
    local BASE = Color3.fromRGB(17, 21, 39)
    local TRACK = Color3.fromRGB(43, 45, 68)
    local TINT = Color3.fromRGB(156, 128, 239)
    local HOVER = Color3.fromRGB(178, 177, 221)
    local TIP_BG = Color3.fromRGB(24, 22, 43)
    local TIP_BORDER = Color3.fromRGB(105, 85, 160)
    local DROP_BG = Color3.fromRGB(25, 28, 50)
    local records, surfaces, scopes, pending, dirty, removed = {}, {}, {}, {}, {}, {}
    local deadScopes = {}
    local rootConnections = {}
    local styling = false
    local stats = {
        InitialScans = 0,
        Styled = 0,
        ImageSurfaces = 0,
        GradientSurfaces = 0,
        AnimationTicks = 0,
        PropertyWrites = 0,
        TextureWrites = 0,
        LastBatch = 0
    }
    state.SilkDiagnostics = stats
    state.SilkMode = textureId and 'Shared baked silk' or 'Shared gradient fallback'
    state.MotionEnabled = true
    local function colored(c)
        local _, saturation, value = c:ToHSV()
        return saturation > .16 and value > .07
    end

    local function muted(c)
        local _, saturation, value = c:ToHSV()
        if saturation <= .025 or value <= .025 then
            return c
        end
        return Color3.fromHSV(.735, math.min(saturation, .48), value)
    end

    local function panel(obj)
        return obj:IsA('Frame') or obj:IsA('ScrollingFrame') or obj:IsA('TextButton')
    end

    local function blank(obj)
        return panel(obj) and (not obj:IsA('TextButton') or obj.Text == '')
    end

    local function layout(obj)
        return obj:FindFirstChildOfClass('UIListLayout') or obj:FindFirstChildOfClass('UIGridLayout') or obj:FindFirstChildOfClass('UIPageLayout')
    end

    local function holder(obj)
        return obj and (obj.Name:match('Children$') ~= nil or obj:IsA('ScrollingFrame') or layout(obj) ~= nil)
    end

    local function shown(obj)
        local p = obj
        while p do
            if p:IsA('GuiObject') and not p.Visible then
                return false
            end
            if p:IsA('ScreenGui') and not p.Enabled then
                return false
            end
            p = p.Parent
        end
        return obj.Parent ~= nil
    end

    local function belongs(obj, root)
        return root.Parent ~= nil and (obj == root or (obj.Parent ~= nil and obj:IsDescendantOf(root)))
    end

    local function excluded(obj, root)
        local p = obj
        while p and p ~= root do
            if p.Name:sub(1, 6) == 'AZURA_' or p.Name == 'CustomChildren' then
                return true
            end
            p = p.Parent
        end
        return false
    end

    local function addConnection(r, signal, fn)
        local c = signal:Connect(fn)
        r.connections[#r.connections + 1] = c
        return c
    end

    local function mark(r)
        if not styling and alive() and records[r.obj] == r then
            dirty[r.obj] = r
        end
    end

    local function record(obj, root)
        local r = records[obj]
        if r then
            return r
        end
        r = {
            obj = obj,
            root = root,
            original = {},
            applied = {},
            targets = {},
            connections = {},
            watched = {},
            made = {}
        }
        records[obj] = r
        stats.Styled = stats.Styled + 1
        return r
    end

    local function write(obj, prop, value)
        if obj[prop] ~= value then
            obj[prop] = value
            stats.PropertyWrites = stats.PropertyWrites + 1
        end
    end

    local function target(r, prop, value)
        if not r.watched[prop] then
            r.original[prop] = r.obj[prop]
            r.watched[prop] = true
            addConnection(r, r.obj:GetPropertyChangedSignal(prop), function()
                if styling or records[r.obj] ~= r or not alive() then
                    return
                end
                local current = r.obj[prop]
                if current ~= r.applied[prop] then
                    r.original[prop] = current
                    mark(r)
                end
            end)
        end
        r.targets[prop] = value
    end

    local function apply(r)
        if not belongs(r.obj, r.root) then
            return
        end
        if r.before then
            r.before(r)
        end
        for prop, value in pairs(r.targets) do
            local current = r.obj[prop]
            if r.applied[prop] ~= nil and current ~= r.applied[prop] then
                r.original[prop] = current
            end
            local desired = value
            if type(value) == 'function' then
                desired = value(r.original[prop])
            end
            if desired ~= nil then
                r.applied[prop] = desired
                write(r.obj, prop, desired)
            end
        end
    end

    local function release(r, restore)
        if records[r.obj] ~= r then
            return
        end
        records[r.obj], dirty[r.obj], surfaces[r.obj] = nil, nil, nil
        disconnectAll(r.connections)
        for _, made in ipairs(r.made) do
            pcall(function()
                made:Destroy()
            end)
        end
        if restore and r.obj.Parent then
            for prop, value in pairs(r.original) do
                pcall(function()
                    if r.obj[prop] == r.applied[prop] then
                        r.obj[prop] = value
                    end
                end)
            end
            if r.native and r.native.Parent then
                pcall(function()
                    r.native.Enabled = r.nativeWas
                end)
            end
        end
    end

    local function moduleFor(obj)
        local m = (vape.Modules and vape.Modules[obj.Name]) or (fsf.Modules and fsf.Modules[obj.Name])
        if m and (m.Object == obj or (obj.Parent and obj.Parent.Parent and obj.Parent.Parent.Name == 'Search')) then
            return m
        end
        local lm = vape.Legit and vape.Legit.Modules and vape.Legit.Modules[obj.Name]
        if lm and lm.Object == obj then
            return lm
        end
    end

    local function attachNative(r)
        if not (r.isModule or r.suppressNative) or r.native then
            return
        end
        local g = r.obj:FindFirstChildOfClass('UIGradient')
        if g and g.Name:sub(1, 6) ~= 'AZURA_' then
            r.native, r.nativeWas = g, g.Enabled
            addConnection(r, g:GetPropertyChangedSignal('Enabled'), function()
                if not styling and alive() then
                    if g.Enabled then
                        r.nativeWas = true
                    end
                    mark(r)
                end
            end)
        end
    end

    local function suppressNative(r)
        r.suppressNative = true
        local previous = r.before
        r.before = function(self)
            if previous then
                previous(self)
            end
            attachNative(self)
            if self.native and self.native.Parent and self.native.Enabled then
                write(self.native, 'Enabled', false)
            end
        end
    end

    local function makeRow(r, isModule, inner)
        local obj = r.obj
        r.kind, r.isModule = 'row', isModule
        r.module = isModule and moduleFor(obj) or nil
        r.hover = false
        attachNative(r)
        r.before = function(self)
            attachNative(self)
            if self.native and self.native.Parent and self.native.Enabled then
                write(self.native, 'Enabled', false)
            end
        end

        local function selected()
            local m = moduleFor(obj)
            return m and m.Enabled == true
        end
        target(r, 'BackgroundTransparency', function()
            if selected() then
                return r.hover and .73 or .80
            end
            return r.hover and .90 or (inner and .98 or 1)
        end)
        target(r, 'BackgroundColor3', function()
            return selected() and TINT or HOVER
        end)
        addConnection(r, obj.MouseEnter, function()
            r.hover = true
            mark(r)
        end)
        addConnection(r, obj.MouseLeave, function()
            r.hover = false
            mark(r)
        end)
        if isModule then
            local d = obj:FindFirstChild('Divider')
            if d and d:IsA('GuiObject') then
                addConnection(r, d:GetPropertyChangedSignal('Visible'), function()
                    mark(r)
                end)
            end
        end
    end

    local function fallbackSurface(r)
        local obj = r.obj
        local existing = obj:FindFirstChildOfClass('UIGradient')
        if existing then
            target(r, 'BackgroundColor3', BASE)
            return
        end
        local g = Instance.new('UIGradient')
        g.Name = 'AZURA_SilkGradient'
        g.Rotation = 90
        g.Parent = obj
        r.made[#r.made + 1] = g
        r.gradient = g
        target(r, 'BackgroundColor3', white)
        if not obj.Name:match('Overlay$') then
            target(r, 'BackgroundTransparency', 0)
        end
        g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, BASE), ColorSequenceKeypoint.new(1, Color3.fromRGB(48, 29, 77)) })
        surfaces[obj] = r
        stats.GradientSurfaces = stats.GradientSurfaces + 1
    end

    local function makeSurface(r, primary)
        local obj = r.obj
        r.kind = 'surface'
        if primary and textureId and blank(obj) and not layout(obj) then
            local image = Instance.new('ImageLabel')
            image.Name = 'AZURA_SilkField'
            image.BackgroundTransparency = 1
            image.Image = textureId
            image.ImageTransparency = 0
            image.Size = UDim2.fromScale(1, 1)
            image.Position = UDim2.fromOffset(0, 0)
            image.ZIndex = obj.ZIndex - 1
            image.Active = false
            image.Selectable = false
            pcall(function()
                image.Interactable = false
            end)
            image.ImageRectSize = Vector2.new(TEX_W, TEX_H)
            image.ImageRectOffset = Vector2.new(0, 0)
            local corner = obj:FindFirstChildOfClass('UICorner')
            if corner then
                local copy = Instance.new('UICorner')
                copy.CornerRadius = corner.CornerRadius
                copy.Parent = image
            end
            image.Parent = obj
            r.made[#r.made + 1] = image
            r.image = image
            target(r, 'BackgroundTransparency', 1)
            target(r, 'BackgroundColor3', BASE)
            surfaces[obj] = r
            stats.ImageSurfaces = stats.ImageSurfaces + 1
        else
            fallbackSurface(r)
        end
    end
    local logos = {
        VapeLogo = true,
        V4Logo = true,
        Logo = true,
        Logo2 = true,
        Blur = true,
        Cover = true
    }
    local chrome = {
        Dots = true,
        Settings = true,
        Arrow = true,
        Back = true,
        Close = true,
        Expand = true,
        Pin = true,
        Search = true,
        Icon = true,
        Legit = true,
        LegitDivider = true,
        Bind = true
    }
    local protected = {
        Shadow = true,
        Blur = true,
        Slider = true,
        Fill = true,
        Preview = true,
        Rainbow = true,
        Cover = true,
        Icon = true,
        Bind = true,
        VapeLogo = true,
        V4Logo = true,
        Logo = true,
        Logo2 = true
    }
    local function themeControl(obj, root)
        local option = vape.GUIColor
        local slider = type(option) == 'table' and option.Object or nil
        if typeof(slider) ~= 'Instance' then
            return false
        end
        local parent = slider.Parent
        local p = obj
        while p and p ~= root do
            if p == slider then
                return true
            end
            if p.Parent == parent then
                local name, prefix = p.Name, slider.Name
                if name == prefix .. 'Custom color' or name == prefix .. 'Saturation' or name == prefix .. 'Vibrance' then
                    return true
                end
            end
            p = p.Parent
        end
        return false
    end

    local categoryImages = {
        Combat = 'rbxassetid://14368312652',
        Blatant = 'rbxassetid://14368306745',
        Render = 'rbxassetid://14368350193',
        Utility = 'rbxassetid://14368359107',
        World = 'rbxassetid://14368362492',
        Inventory = 'rbxassetid://14928011633',
        Friends = 'rbxassetid://14397462778',
        Targets = 'rbxassetid://14397462778',
        Profiles = 'rbxassetid://14397465323',
        ['Text GUI'] = 'rbxassetid://14368355456',
        ['Target Info'] = 'rbxassetid://14368354234',
        Radar = 'rbxassetid://14368343291'
    }

    local function categoryImage(obj)
        if obj.Name ~= 'Icon' or not obj.Parent or not (obj:IsA('ImageLabel') or obj:IsA('ImageButton')) then
            return nil
        end
        local parent = obj.Parent
        for name, category in pairs(vape.Categories or {}) do
            if category.Object == parent or (category.Button and category.Button.Object == parent) then
                return categoryImages[name]
            end
        end
        if parent:IsDescendantOf(mainWindow) then
            return categoryImages[parent.Name:gsub('Category$', '')]
        end
    end

    local function iconTint(c)
        local _, saturation, value = c:ToHSV()
        if saturation <= .025 then
            return c
        end
        return Color3.fromHSV(.735, math.min(saturation, .25), value)
    end

    local function purpleGradient(sequence)
        local points = {}
        for i, point in ipairs(sequence.Keypoints) do
            points[i] = ColorSequenceKeypoint.new(point.Time, muted(point.Value))
        end
        return ColorSequence.new(points)
    end

    local function colorControl(obj, root)
        local p = obj
        while p and p ~= root do
            if p.Name == 'Preview' or p.Name == 'Rainbow' then
                return true
            end
            if p:FindFirstChild('Preview') and p:FindFirstChild('Rainbow') then
                return true
            end
            if p.Name:match('SliderCustom color$') or p.Name:match('SliderSaturation$') or p.Name:match('SliderVibrance$') then
                return true
            end
            p = p.Parent
        end
        return false
    end

    local function isTooltip(obj)
        local n = obj.Name:lower()
        return obj:IsA('GuiObject') and (n == 'tooltip' or n == 'floatingtooltip' or n == 'moduletooltip' or n:match('tooltip$') ~= nil)
    end

    local function tooltipAncestor(obj, root)
        local p = obj
        while p do
            if isTooltip(p) then
                return p
            end
            if p == root then
                break
            end
            p = p.Parent
        end
    end

    local function dropdown(obj, root)
        local p = obj
        while p do
            if p.Name:lower():match('dropdown$') then
                return true
            end
            if p == root then
                break
            end
            p = p.Parent
        end
        return false
    end

    local function styleTooltip(r)
        local obj = r.obj
        r.kind = 'tooltip'
        suppressNative(r)
        target(r, 'BackgroundColor3', TIP_BG)
        target(r, 'BackgroundTransparency', 0)
        if obj:IsA('TextLabel') or obj:IsA('TextButton') or obj:IsA('TextBox') then
            target(r, 'TextColor3', WHITE)
        end
        if not obj:FindFirstChildOfClass('UIStroke') then
            local stroke = Instance.new('UIStroke')
            stroke.Name = 'AZURA_TooltipStroke'
            stroke.Color = TIP_BORDER
            stroke.Transparency = .22
            stroke.Thickness = 1
            pcall(function()
                stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            end)
            stroke.Parent = obj
            r.made[#r.made + 1] = stroke
        end
    end

    local function pane(obj)
        if not blank(obj) or layout(obj) then
            return false
        end
        if not obj:FindFirstChild('Title') then
            return false
        end
        for _, child in ipairs(obj:GetChildren()) do
            if child:IsA('GuiObject') and holder(child) then
                return true
            end
        end
        return false
    end

    local function style(root, obj)
        if not belongs(obj, root) or excluded(obj, root) or themeControl(obj, root) then
            return
        end
        if not obj:IsA('GuiObject') then
            if obj:IsA('UIStroke') and not colorControl(obj, root) then
                local r = record(obj, root)
                target(r, 'Color', (tooltipAncestor(obj, root) or dropdown(obj, root)) and TIP_BORDER or muted)
                local previous = styling
                styling = true
                apply(r)
                styling = previous
                return
            end
            if obj:IsA('UIGradient') and obj.Parent then
                local parent = obj.Parent
                local existing = records[parent]
                if existing then
                    attachNative(existing)
                    mark(existing)
                end
                if not colorControl(obj, root) and not logos[parent.Name] then
                    local r = record(obj, root)
                    target(r, 'Color', purpleGradient)
                    local previous = styling
                    styling = true
                    apply(r)
                    styling = previous
                end
            end
            return
        end
        local old = records[obj]
        if old then
            if old.kind == 'tooltip' then
                return
            end
            if isTooltip(obj) then
                release(old, true)
            elseif old.kind == 'dropdown-shell' or old.kind == 'dropdown-option' then
                return
            elseif obj ~= root and panel(obj) and old.kind ~= 'surface' and pane(obj) then
                release(old, true)
            elseif obj ~= root and panel(obj) and old.kind ~= 'surface' and old.kind ~= 'holder' and holder(obj) then
                release(old, true)
            else
                return
            end
        end
        local p = obj.Parent
        local r = record(obj, root)
        local inColor = colorControl(obj, root)
        local categoryAsset = categoryImage(obj)
        if categoryAsset then
            r.kind = 'category-icon'
            target(r, 'Image', categoryAsset)
            target(r, 'ImageColor3', iconTint)
            suppressNative(r)
        elseif isTooltip(obj) then
            styleTooltip(r)
        elseif tooltipAncestor(obj, root) then
            if obj:IsA('TextLabel') or obj:IsA('TextButton') then
                target(r, 'TextColor3', WHITE)
            end
            if obj:IsA('ImageLabel') or obj:IsA('ImageButton') then
                target(r, 'ImageColor3', function(c)
                    return colored(c) and muted(c) or c
                end)
            end
            target(r, 'BackgroundColor3', function(c)
                return colored(c) and muted(c) or c
            end)
        elseif obj == root then
            if obj:IsA('TextLabel') then
                target(r, 'BackgroundColor3', BASE)
                target(r, 'TextColor3', WHITE)
            else
                makeSurface(r, true)
            end
        elseif not inColor and not logos[obj.Name] then
            local text = obj:IsA('TextButton') or obj:IsA('TextLabel') or obj:IsA('TextBox')
            if text then
                target(r, 'TextColor3', WHITE)
                if obj:IsA('TextBox') then
                    target(r, 'PlaceholderColor3', Color3.fromRGB(166, 174, 198))
                end
            end
            if obj:IsA('ImageLabel') or obj:IsA('ImageButton') then
                if not logos[p.Name] then
                    target(r, 'ImageColor3', iconTint)
                end
            end
            if panel(obj) and not protected[obj.Name] then
                local isDrop = dropdown(obj, root)
                local wide = obj.Size.X.Scale >= .65 or obj.Size.X.Offset >= 140 or obj.AbsoluteSize.X >= 125
                local m = moduleFor(obj)
                if isDrop and obj.Name == 'BKG' and blank(obj) then
                    suppressNative(r)
                    makeSurface(r, true)
                    r.kind = 'dropdown-shell'
                elseif isDrop and obj.Name:lower():match('dropdown$') then
                    r.kind = 'dropdown-shell'
                    suppressNative(r)
                    target(r, 'BackgroundColor3', DROP_BG)
                    target(r, 'BackgroundTransparency', 1)
                elseif isDrop and obj:IsA('TextButton') and (obj.Name:match('Option$') or obj.Text ~= '') then
                    makeRow(r, false, true)
                    suppressNative(r)
                    r.kind = 'dropdown-option'
                elseif pane(obj) or (p.Name == 'Shadow' and blank(obj) and wide) then
                    makeSurface(r, false)
                elseif holder(obj) then
                    r.kind = 'holder'
                    target(r, 'BackgroundTransparency', 1)
                elseif obj.Name == 'Knob' then
                    if p.Name == 'Knob' then
                        target(r, 'BackgroundColor3', WHITE)
                    else
                        target(r, 'BackgroundColor3', function(c)
                            return muted(c)
                        end)
                    end
                elseif obj:IsA('TextButton') and (m ~= nil or (wide and (holder(p) or isDrop or obj.Text ~= ''))) then
                    makeRow(r, m ~= nil, isDrop)
                elseif obj.Name == 'Dropdown' and isDrop then
                    target(r, 'BackgroundTransparency', 1)
                elseif obj.Name == 'Overlays' and wide then
                    target(r, 'BackgroundTransparency', 1)
                elseif obj.Name == 'Divider' or obj.Name == 'LegitDivider' then
                    target(r, 'BackgroundColor3', function(c)
                        return muted(c)
                    end)
                elseif obj.BackgroundTransparency < 1 or colored(obj.BackgroundColor3) then
                    target(r, 'BackgroundColor3', function(c)
                        return muted(c)
                    end)
                end
            elseif not logos[obj.Name] then
                target(r, 'BackgroundColor3', muted)
            end
            if obj.Name == 'Fill' or obj.Name == 'Slider' or obj.Name == 'Knob' then
                target(r, 'BackgroundColor3', muted)
            end
            if obj:IsA('ScrollingFrame') then
                target(r, 'ScrollBarImageColor3', Color3.fromRGB(122, 125, 157))
            end
        end
        if next(r.targets) == nil and #r.made == 0 and #r.connections == 0 then
            records[obj] = nil
            return
        end
        local previous = styling
        styling = true
        apply(r)
        styling = previous
    end

    local function safeStyle(root, obj)
        local previous = styling
        local ok, err = pcall(style, root, obj)
        styling = previous
        if not ok then
            state.SilkStyleError = tostring(err)
            local r = records[obj]
            if r then pcall(release, r, true) end
        end
    end

    local function register(root)
        if typeof(root) ~= 'Instance' or scopes[root] or not root:IsA('GuiObject') or not root.Parent then
            return
        end
        local info = { connections = {} }
        scopes[root] = info
        info.connections[1] = root.DescendantAdded:Connect(function(obj)
            if alive() and not excluded(obj, root) then
                pending[obj] = root
                if obj.Name == 'Title' or obj.Name == 'Children' or obj:IsA('UIListLayout') or obj:IsA('UIGridLayout') or obj:IsA('UIPageLayout') then
                    local p = obj.Parent
                    if p and p ~= root then
                        pending[p] = root
                        if p.Parent and p.Parent ~= root then
                            pending[p.Parent] = root
                        end
                    end
                end
            end
        end)
        info.connections[2] = root.DescendantRemoving:Connect(function(obj)
            if records[obj] then
                removed[obj] = records[obj]
            end
            pending[obj] = nil
        end)
        info.connections[3] = root:GetPropertyChangedSignal('Parent'):Connect(function()
            if not root.Parent then
                deadScopes[root] = true
            end
        end)
        safeStyle(root, root)
        stats.InitialScans = stats.InitialScans + 1
        for _, obj in ipairs(root:GetDescendants()) do
            safeStyle(root, obj)
        end
    end
    local heartbeat
    undo(function()
        if heartbeat then
            heartbeat:Disconnect()
        end
        disconnectAll(rootConnections)
        for _, scope in pairs(scopes) do
            disconnectAll(scope.connections)
        end
        local all = {}
        for _, r in pairs(records) do
            all[#all + 1] = r
        end
        for _, r in ipairs(all) do
            release(r, true)
        end
        table.clear(pending)
        table.clear(dirty)
        table.clear(removed)
        table.clear(scopes)
        table.clear(deadScopes)
    end)

    local function rootCandidate(child)
        if not child:IsA('GuiObject') then
            return false
        end
        if isTooltip(child) or child.Name == 'Search' or child.Name == 'GUICategory' or child.Name:match('Category$') or child.Name:match('CategoryList$') or child.Name:match('TextWindow$') or child.Name == 'LegitGUI' then
            return true
        end
        for _, category in pairs(vape.Categories) do
            if category.Object == child then
                return true
            end
        end
        return false
    end
    register(mainWindow)
    for _, category in pairs(vape.Categories) do
        local obj = category.Object
        if typeof(obj) == 'Instance' and (obj.Parent == clickRoot or category.Type == 'Overlay') then
            register(obj)
        end
    end
    if vape.Legit and vape.Legit.Window then
        register(vape.Legit.Window)
    end
    for _, child in ipairs(clickRoot:GetChildren()) do
        if rootCandidate(child) then
            register(child)
        end
    end
    local scaled = clickRoot.Parent
    if scaled then
        for _, child in ipairs(scaled:GetChildren()) do
            if isTooltip(child) then
                register(child)
            end
        end
        rootConnections[#rootConnections + 1] = scaled.ChildAdded:Connect(function(child)
            if child.Name:match('Overlay$') or child.Name == 'LegitGUI' or isTooltip(child) then
                pending[child] = false
            end
        end)
    end
    rootConnections[#rootConnections + 1] = clickRoot.ChildAdded:Connect(function(child)
        if rootCandidate(child) then
            pending[child] = false
        end
    end)
    local guiRoot = vape.gui or vape.GUI or scaled or clickRoot
    local function discoverTip(obj)
        if not isTooltip(obj) then
            return
        end
        for root in pairs(scopes) do
            if belongs(obj, root) then
                safeStyle(root, obj)
                return
            end
        end
        register(obj)
    end
    if typeof(guiRoot) == 'Instance' then
        for _, child in ipairs(guiRoot:GetDescendants()) do
            discoverTip(child)
        end
        rootConnections[#rootConnections + 1] = guiRoot.DescendantAdded:Connect(function(child)
            if alive() then
                discoverTip(child)
            end
        end)
    end
    local samples = {}
    for i = 1, #grid, 2 do
        samples[#samples + 1] = tonumber(grid:sub(i, i + 1), 16)
    end

    local function gridColor(x, y)
        local gx = math.clamp(x / TEX_W * 32 - .5, 0, 31)
        local gy = math.clamp(y / TEX_H * 20 - .5, 0, 19)
        local ix, iy = math.floor(gx), math.floor(gy)
        local jx, jy = math.min(ix + 1, 31), math.min(iy + 1, 19)
        local fx, fy = gx - ix, gy - iy
        local a, b, c, d = (iy * 32 + ix) * 3 + 1,(iy * 32 + jx) * 3 + 1,(jy * 32 + ix) * 3 + 1,(jy * 32 + jx) * 3 + 1
        local function channel(k)
            local top = samples[a + k] * (1 - fx) + samples[b + k] * fx
            local bottom = samples[c + k] * (1 - fx) + samples[d + k] * fx
            return math.floor(top * (1 - fy) + bottom * fy + .5)
        end
        return Color3.fromRGB(channel(0), channel(1), channel(2))
    end

    local function crop(obj, t)
        local viewport = clickRoot.AbsoluteSize
        local origin = clickRoot.AbsolutePosition
        local size, pos = obj.AbsoluteSize, obj.AbsolutePosition
        if size.X < 1 or size.Y < 1 or viewport.X < 1 or viewport.Y < 1 then
            return
        end
        local zoom = .83
        local spanX, spanY = TEX_W * zoom, TEX_H * zoom
        local sx, sy = spanX / viewport.X, spanY / viewport.Y
        local w = math.clamp(math.floor(size.X * sx + .5), 1, TEX_W)
        local h = math.clamp(math.floor(size.Y * sy + .5), 1, TEX_H)
        local dx = (TEX_W - spanX) * .5 + math.sin(t * .21) * 52 + math.sin(t * .09) * 12
        local dy = (TEX_H - spanY) * .5 + math.sin(t * .16 + 1.1) * 32
        local x = math.clamp((pos.X - origin.X) * sx + dx, 0, TEX_W - w)
        local y = math.clamp((pos.Y - origin.Y) * sy + dy, 0, TEX_H - h)
        return x, y, w, h
    end
    local t, elapsed, gradientElapsed = 0, 0, 0
    local function animate(dt)
        local visible = false
        for obj, r in pairs(surfaces) do
            if shown(obj) and obj.AbsoluteSize.X > 0 and obj.AbsoluteSize.Y > 0 then
                visible = true
                break
            end
        end
        if not visible then
            return
        end
        if state.MotionEnabled then
            t = t + dt
        end
        gradientElapsed = gradientElapsed + dt
        local updateGradient = gradientElapsed >= .20
        if updateGradient then
            gradientElapsed = 0
        end
        stats.AnimationTicks = stats.AnimationTicks + 1
        for obj, r in pairs(surfaces) do
            if shown(obj) then
                local x, y, w, h = crop(obj, t)
                if x then
                    if r.image then
                        if r.x ~= x or r.y ~= y then
                            r.image.ImageRectOffset = Vector2.new(x, y)
                            r.x, r.y = x, y
                            stats.TextureWrites = stats.TextureWrites + 1
                        end
                        if r.w ~= w or r.h ~= h then
                            r.image.ImageRectSize = Vector2.new(w, h)
                            r.w, r.h = w, h
                            stats.TextureWrites = stats.TextureWrites + 1
                        end
                    elseif r.gradient and (updateGradient or not r.hasSample) then
                        local key = tostring(math.floor((x + w * .5) / 3)) .. ':' .. tostring(math.floor(y / 3)) .. ':' .. tostring(math.floor(h / 3))
                        if key ~= r.sampleKey then
                            r.gradient.Color = ColorSequence.new({
                                ColorSequenceKeypoint.new(0, gridColor(x + w * .50, y)),
                                ColorSequenceKeypoint.new(.5, gridColor(x + w * .50, y + h * .5)),
                                ColorSequenceKeypoint.new(1, gridColor(x + w * .50, y + h - 1))
                            })
                            r.sampleKey = key
                        end
                        r.hasSample = true
                    end
                end
            end
        end
    end
    local frameSignal = Run.PreRender or Run.RenderStepped or Run.Heartbeat
    heartbeat = frameSignal:Connect(function(dt)
        if not alive() then
            return
        end
        elapsed = elapsed + dt
        local count = 0
        for root in pairs(deadScopes) do
            deadScopes[root] = nil
            if not root.Parent and scopes[root] then
                disconnectAll(scopes[root].connections)
                scopes[root] = nil
                local dispose = {}
                for _, r in pairs(records) do
                    if r.root == root then
                        dispose[#dispose + 1] = r
                    end
                end
                for _, r in ipairs(dispose) do
                    release(r, false)
                end
            end
        end
        for obj, r in pairs(removed) do
            removed[obj] = nil
            if not belongs(obj, r.root) then
                release(r, true)
            end
        end
        for obj, root in pairs(pending) do
            pending[obj] = nil
            if root == false then
                local ok, err = pcall(register, obj)
                if not ok then state.SilkStyleError = tostring(err) end
            else
                safeStyle(root, obj)
            end
            count = count + 1
            if count >= 120 then
                break
            end
        end
        local changed = 0
        styling = true
        for obj, r in pairs(dirty) do
            dirty[obj] = nil
            if records[obj] == r and belongs(obj, r.root) then
                local ok, reason = pcall(apply, r)
                if not ok then
                    state.SilkUpdateError = tostring(reason)
                    release(r, true)
                end
            end
            changed = changed + 1
            if changed >= 160 then
                break
            end
        end
        styling = false
        stats.LastBatch = count + changed
        if elapsed >= 1 / 60 then
            local step = math.min(elapsed, .10)
            elapsed = 0
            local ok, err = pcall(animate, step)
            if not ok then state.SilkAnimationError = tostring(err) end
        end
    end)
    state.GalaxyPanels = stats.ImageSurfaces + stats.GradientSurfaces
    animate(0)
    return state.GalaxyPanels
end

local function installSkybox()
    local lighting = game:GetService('Lighting')
    local storage = game:GetService('ReplicatedStorage')
    local players = game:GetService('Players')
    local fields = {
        'SkyboxBk',
        'SkyboxDn',
        'SkyboxFt',
        'SkyboxLf',
        'SkyboxRt',
        'SkyboxUp'
    }
    local presets = {
        RealisticSky = { 144933338, 144931530, 144933262, 144933244, 144933299, 144931564 },
        NightTime = {
            6123663583,
            6123664133,
            6123666950,
            6123668090,
            6123668561,
            6123668964
        },
        PinkSky = { 271042516, 271077243, 271042556, 271042310, 271042467, 271077958 },
        NightTimeV2 = { 12064107, 12064152, 12064121, 12063984, 12064115, 12064131 },
        RealisticSkyV2 = {
            6778646360,
            6778658683,
            6778648039,
            6778649136,
            6778650519,
            6778658364
        },
        PurpleSkybox = {
            8107841671,
            6444884785,
            8107841671,
            8107841671,
            8107841671,
            8107849791
        },
        PurpleSky = { 433274085, 433274194, 433274131, 433274370, 433274429, 433274285 },
        PinkMountainSky = {
            160188495,
            160188614,
            160188609,
            160188589,
            160188597,
            160188588
        },
        Tropic = { 169210090, 169210108, 169210121, 169210133, 169210143, 169210149 },
        Sunset = { 323494035, 323494368, 323494130, 323494252, 323494067, 323493360 }
    }
    local options = {
        'RealisticSky',
        'RealisticSkyV2',
        'NightTime',
        'NightTimeV2',
        'PinkSky',
        'PinkMountainSky',
        'PurpleSkybox',
        'PurpleSky',
        'Tropic',
        'Sunset'
    }
    local module, maid, preset, enabled, owned = nil, nil, nil, false, nil
    local connections, flags = {}, {}
    local cameraConnection, selected = nil, 'RealisticSky'
    local settleAt, clock = 0, 0
    local disposed = false
    local function flag(name)
        local obj = storage:FindFirstChild(name)
        if not obj then
            return false
        end
        if obj:IsA('BoolValue') then
            return obj.Value
        end
        if obj:IsA('NumberValue') or obj:IsA('IntValue') then
            return obj.Value ~= 0
        end
        if obj:IsA('StringValue') then
            local v = obj.Value:lower()
            return v ~= '' and v ~= 'false' and v ~= '0'
        end
        return true
    end
    local stopFlags = {
        'GoalCelebration',
        'goalScored',
        'GamePaused',
        'CutsceneActive',
        'ShowHalftimeScreen',
        'ShowFullTimeScreen',
        'KickoffActive',
        'BallPlacement',
        'timerPaused'
    }
    local function playable()
        if disposed or not alive() or not enabled then
            return false
        end
        local start = storage:FindFirstChild('hasGameStarted')
        if not start or not start:IsA('BoolValue') or start.Value ~= true then
            return false
        end
        local cam = workspace.CurrentCamera
        if not cam or cam.CameraType ~= Enum.CameraType.Custom then
            return false
        end
        local p = players.LocalPlayer
        if not p or not p.Character or (p.Team and p.Team.Name == 'Spectator') then
            return false
        end
        local status = p.Character:FindFirstChild('Status')
        if status and status:FindFirstChild('CameraOverride') then
            return false
        end
        local phase = storage:FindFirstChild('MatchState')
        if phase and phase:IsA('ValueBase') then
            local s = tostring(phase.Value):lower():gsub('[%s_-]', '')
            if s:find('goal') or s:find('halftime') or s:find('fulltime') or s:find('penalt') or s:find('end') or s:find('cutscene') or s:find('lobby') or s:find('intermission') then
                return false
            end
        end
        for _, name in ipairs(stopFlags) do
            if flag(name) then
                return false
            end
        end
        local native = (vape.Legit and vape.Legit.Modules and vape.Legit.Modules.Atmosphere) or (fsf.Modules and fsf.Modules.Atmosphere)
        if native and native.Enabled then
            return false
        end
        return true
    end

    local function getSky()
        local found
        for _, child in ipairs(lighting:GetChildren()) do
            if child:IsA('Sky') then
                if found then
                    return nil
                end
                found = child
            end
        end
        if found and found.Name == 'Sky' then
            return found
        end
        return nil
    end

    local function restore()
        local old = owned
        owned = nil
        if not old or old.sky.Parent ~= lighting then
            return
        end
        for _, key in ipairs(fields) do
            if old.applied[key] and old.sky[key] == old.applied[key] then
                pcall(function()
                    old.sky[key] = old.original[key]
                end)
            end
        end
    end

    local function suspend()
        restore()
        settleAt = clock + .8
    end

    local function tick()
        if not playable() then
            suspend()
            return
        end
        local sky = getSky()
        if not sky then
            suspend()
            return
        end
        if owned then
            if owned.sky ~= sky or owned.preset ~= selected then
                suspend()
                return
            end
            for _, key in ipairs(fields) do
                if sky[key] ~= owned.applied[key] then
                    suspend()
                    return
                end
            end
            return
        end
        if clock < settleAt then
            return
        end
        local ids = presets[selected]
        if not ids then
            return
        end
        local record = { sky = sky, preset = selected, original = {}, applied = {} }
        for _, key in ipairs(fields) do
            record.original[key] = sky[key]
        end
        owned = record
        local ok, err = pcall(function()
            for i, key in ipairs(fields) do
                sky[key] = 'rbxassetid://' .. ids[i]
                record.applied[key] = sky[key]
            end
        end)
        if not ok then
            suspend()
            state.SkyboxApplyError = tostring(err)
        end
    end

    local function connect(signal, fn)
        local c = signal:Connect(fn)
        connections[#connections + 1] = c
        return c
    end

    local function watchFlag(obj)
        if not obj or flags[obj] then
            return
        end
        local watched = obj.Name == 'hasGameStarted' or obj.Name == 'MatchState'
        for _, name in ipairs(stopFlags) do
            if obj.Name == name then
                watched = true
                break
            end
        end
        if watched then
            if obj:IsA('ValueBase') then
                flags[obj] = obj:GetPropertyChangedSignal('Value'):Connect(suspend)
            end
            suspend()
        end
    end

    local function cameraWatch()
        if cameraConnection then
            cameraConnection:Disconnect()
            cameraConnection = nil
        end
        suspend()
        local cam = workspace.CurrentCamera
        if cam then
            cameraConnection = cam:GetPropertyChangedSignal('CameraType'):Connect(suspend)
        end
    end

    local function stop()
        enabled = false
        restore()
        disconnectAll(connections)
        for obj, c in pairs(flags) do
            c:Disconnect()
            flags[obj] = nil
        end
        if cameraConnection then
            cameraConnection:Disconnect()
            cameraConnection = nil
        end
    end

    local function start()
        stop()
        enabled = true
        settleAt = clock + .8
        for _, obj in ipairs(storage:GetChildren()) do
            watchFlag(obj)
        end
        connect(storage.ChildAdded, function(obj)
            watchFlag(obj)
        end)
        connect(storage.ChildRemoved, function(obj)
            if flags[obj] then
                flags[obj]:Disconnect()
                flags[obj] = nil
                suspend()
            end
        end)
        connect(lighting.ChildAdded, function(obj)
            if obj:IsA('Sky') then
                suspend()
            end
        end)
        connect(lighting.ChildRemoved, function(obj)
            if obj:IsA('Sky') then
                suspend()
            end
        end)
        connect(workspace:GetPropertyChangedSignal('CurrentCamera'), cameraWatch)
        cameraWatch()
        local p = players.LocalPlayer
        if p then
            connect(p.CharacterAdded, suspend)
            connect(p.CharacterRemoving, suspend)
            connect(p:GetPropertyChangedSignal('Team'), suspend)
        end
        local elapsed = 0
        connect(Run.Heartbeat, function(dt)
            if not alive() or disposed then
                stop()
                return
            end
            clock = clock + dt
            elapsed = elapsed + dt
            if elapsed >= .10 then
                elapsed = 0
                tick()
            end
        end)
    end
    assert(not (thefunny.get and thefunny.get('Skybox')) and not (vape.Modules and vape.Modules.Skybox), 'Skybox module already exists')
    module, maid = thefunny.module('Render', {
        Name = 'Skybox', Tooltip = 'Changes the skybox.',
        Function = function(on)
            if disposed or not alive() then
                return
            end
            if module and type(module.Enabled) == 'boolean' then
                on = module.Enabled
            end
            if on then
                start()
            else
                stop()
            end
        end
    })
    assert(module, 'Could not register Skybox: ' .. tostring(maid))
    trackModule('Skybox', module, maid)
    undo(function()
        disposed = true
        stop()
        if module.Enabled and type(module.Toggle) == 'function' then
            pcall(module.Toggle, module)
        end
        if thefunny.modules.Skybox == module then
            thefunny.modules.Skybox = nil
        end
    end)
    preset = thefunny.option(module, 'Dropdown', {
        Name = 'Preset', List = options, Function = function(value)
            if alive() and not disposed and presets[value] and value ~= selected then
                selected = value
                suspend()
            end
        end
    })
    if preset and presets[preset.Value] then
        selected = preset.Value
    end
    state.Skybox = module
    return module
end

local function installAzuraLighting()
    local name = 'AzuraLighting'
    assert(not (thefunny.get and thefunny.get(name)) and not (vape.Modules and vape.Modules[name]), name .. ' already exists')
    local module, maid
    local enabled, disposed = false, false
    local strength = 0.75
    local bloomEnabled = true
    local camera, grade, glow, cameraTypeConnection, workspaceConnection
    local function clearCamera()
        if cameraTypeConnection then
            cameraTypeConnection:Disconnect()
            cameraTypeConnection = nil
        end
        if grade then
            pcall(function()
                grade:Destroy()
            end)
            grade = nil
        end
        if glow then
            pcall(function()
                glow:Destroy()
            end)
            glow = nil
        end
        camera = nil
    end

    local function refresh()
        if not enabled or disposed or not alive() or not camera or not grade or not glow then
            return
        end
        local visible = camera == workspace.CurrentCamera and camera.CameraType ~= Enum.CameraType.Scriptable
        local s = strength
        grade.TintColor = Color3.new(1 - 0.035 * s, 1 - 0.47 * s, 1 - 0.075 * s)
        grade.Brightness = -0.065 * s
        grade.Contrast = 0.25 * s
        grade.Saturation = 0.12 * s
        glow.Intensity = 0.55 * s
        glow.Size = 32
        glow.Threshold = 0.85
        grade.Enabled = visible and s > 0
        glow.Enabled = visible and s > 0 and bloomEnabled
    end

    local function attachCamera()
        clearCamera()
        if not enabled or disposed or not alive() then
            return
        end
        camera = workspace.CurrentCamera
        if not camera then
            return
        end
        local ok, err = pcall(function()
            grade = Instance.new('ColorCorrectionEffect')
            grade.Name = 'AZURA_TokyoGrade'
            grade.Enabled = false
            glow = Instance.new('BloomEffect')
            glow.Name = 'AZURA_TokyoBloom'
            glow.Enabled = false
            grade.Parent = camera
            glow.Parent = camera
            cameraTypeConnection = camera:GetPropertyChangedSignal('CameraType'):Connect(refresh)
            refresh()
        end)
        if not ok then
            clearCamera()
            state.LightingApplyError = tostring(err)
        end
    end

    local function stop()
        enabled = false
        if workspaceConnection then
            workspaceConnection:Disconnect()
            workspaceConnection = nil
        end
        clearCamera()
    end

    local function start()
        stop()
        enabled = true
        workspaceConnection = workspace:GetPropertyChangedSignal('CurrentCamera'):Connect(attachCamera)
        attachCamera()
    end
    module, maid = thefunny.module('Render', {
        Name = name, Tooltip = 'Gets you ready for victory...',
        Function = function(on)
            if disposed or not alive() then
                return
            end
            if module and type(module.Enabled) == 'boolean' then
                on = module.Enabled
            end
            if on then
                start()
            else
                stop()
            end
        end
    })
    assert(module, 'Could not register ' .. name .. ': ' .. tostring(maid))
    trackModule(name, module, maid)
    state.AzuraLighting = module
    undo(function()
        disposed = true
        stop()
        if module.Enabled and type(module.Toggle) == 'function' then
            pcall(module.Toggle, module)
        end
        if thefunny.modules[name] == module then
            thefunny.modules[name] = nil
        end
    end)
    local slider = thefunny.option(module, 'Slider', {
        Name = 'Intensity', Min = 0, Max = 100, Default = 75, Decimal = 1,
        Function = function(value)
            strength = math.clamp(tonumber(value) or 75, 0, 100) / 100
            refresh()
        end
    })
    if slider and type(slider.Value) == 'number' then
        strength = math.clamp(slider.Value, 0, 100) / 100
    end
    local toggle = thefunny.option(module, 'Toggle', {
        Name = 'Neon bloom', Default = true, Function = function(on)
            bloomEnabled = on == true
            refresh()
        end
    })
    if toggle and type(toggle.Enabled) == 'boolean' then
        bloomEnabled = toggle.Enabled
    end
    refresh()
    return module
end

local function installFeatures()
    local storage = game:GetService('ReplicatedStorage')
    local players = game:GetService('Players')
    local player = players.LocalPlayer
    local function notify(msg)
        if type(thefunny.notify) == 'function' then
            pcall(thefunny.notify, msg, 5, 'info')
        end
    end

    local function registered(name, cat, tooltip, callback)
        if (thefunny.get and thefunny.get(name)) or (vape.Modules and vape.Modules[name]) then
            return nil
        end
        local m, err = thefunny.module(cat, { Name = name, Tooltip = tooltip, Function = function(on)
            if not alive() then
                return
            end
            return callback(on)
        end })
        if not m then
            state.FeatureErrors = state.FeatureErrors or {}
            state.FeatureErrors[name] = tostring(err)
            return nil
        end
        state[name] = m
        trackModule(name, m, err)
        undo(function()
            if m.Enabled then
                pcall(m.Toggle, m)
            end
            if thefunny.modules[name] == m then
                thefunny.modules[name] = nil
            end
        end)
        return m
    end

    local function deactivate(m)
        if m and m.Enabled then
            task.defer(function()
                if alive() and m.Enabled then
                    m:Toggle()
                end
            end)
        end
    end
    local inventory, inventorySession, opening
    local function fireNative(button)
        if not button or not button:IsA('GuiButton') then
            return false
        end
        local signal = button.MouseButton1Click
        if not signal then
            return false
        end
        if type(firesignal) == 'function' then
            local ok = pcall(firesignal, signal)
            if ok then
                return true
            end
        end
        if type(getconnections) == 'function' then
            local ok, connections = pcall(getconnections, signal)
            if ok and type(connections) == 'table' then
                local fired = false
                for _, c in ipairs(connections) do
                    local invoked = false
                    if type(c.Fire) == 'function' then
                        invoked = pcall(c.Fire, c)
                    elseif type(c.Function) == 'function' then
                        invoked = pcall(c.Function)
                    end
                    fired = fired or invoked
                end
                if fired then
                    return true
                end
            end
        end
        return false
    end

    local function restoreInventory(session)
        if not session or inventorySession ~= session then
            return
        end
        inventorySession = nil
        if session.changed then
            session.changed:Disconnect()
        end
        if session.custom.Parent and session.custom.Visible == true and session.customWasHidden then
            session.custom.Visible = false
        end
        if player and player:FindFirstChild('InPlay') then
            if session.buttons.Parent then
                session.buttons.Visible = false
            end
            if session.play and session.play.Parent then
                session.play.Visible = false
            end
        end
        if session.menu.Parent and session.menuWasDisabled then
            session.menu.Enabled = false
        end
    end

    local function openInventory()
        local pg = player and (player:FindFirstChildOfClass('PlayerGui') or player:FindFirstChild('PlayerGui'))
        local menu = pg and (pg:FindFirstChild('Menu') or pg:FindFirstChild('Menu', true))
        local buttons = menu and menu:FindFirstChild('MenuButtons')
        local button = buttons and buttons:FindFirstChild('CustomizeButton', true)
        local custom = menu and menu:FindFirstChild('CustomizationFrame')
        assert(button and custom and custom:IsA('GuiObject'), 'Cosmetic menu not available')
        if custom:GetAttribute('vis') == true then
            return
        end
        if inventorySession then
            restoreInventory(inventorySession)
        end
        local session = { menu = menu, custom = custom, buttons = buttons, play = menu:FindFirstChild('PlayButton'),
            menuWasDisabled = menu:IsA('ScreenGui') and not menu.Enabled, customWasHidden = not custom.Visible }
        inventorySession = session
        if session.menuWasDisabled then
            menu.Enabled = true
        end
        if session.customWasHidden then
            custom.Visible = true
        end
        session.changed = custom:GetAttributeChangedSignal('vis'):Connect(function()
            if custom:GetAttribute('vis') == false then
                task.defer(function()
                    restoreInventory(session)
                end)
            end
        end)
        if not fireNative(button) then
            restoreInventory(session)
            error('Could not activate the native cosmetic menu', 0)
        end
    end
    inventory = registered('InventoryMenu', 'World', 'Opens your inventory.', function(on)
        if not on or opening then
            return
        end
        opening = true
        local ok, err = pcall(openInventory)
        opening = false
        if not ok then
            if inventorySession then
                restoreInventory(inventorySession)
            end
            state.InventoryError = tostring(err)
            notify('Could not open inventory.')
        end
        deactivate(inventory)
    end)
    undo(function()
        local session = inventorySession
        if session then
            if session.custom:GetAttribute('vis') == true then
                fireNative(session.custom:FindFirstChild('CancelButton'))
            end
            restoreInventory(session)
        end
    end)
    state.Inventory = inventory
    if inventory then
        inventory.__VapeFSFOneShot = true
        if typeof(inventory.Object) == 'Instance' and inventory.Object:IsA('TextButton') then
            inventory.Object.Text = inventory.Object.Text:gsub('InventoryMenu', 'Inventory')
        end
    end
    registered('PartialDisabler', 'Utility', 'Weakens the rubberbanding anticheat', function()
    end)
    local recovery, recoverySlider, slow, movementConn
    local recoveryEnabled, slowEnabled = false, false
    local trackSpeeds = setmetatable({}, { __mode = 'k' })
    local negativeValues = setmetatable({}, { __mode = 'k' })
    local recoveryNames = {
        Stumble = true,
        StumbleB = true,
        StumbleLonger = true,
        StandingTackleL = true,
        StandingTackleR = true,
        SlideTackleL = true,
        SlideTackleR = true,
        RoughTackle = true,
        PushedBack1 = true,
        PushedBack2 = true
    }
    local stunTracks = {
        Stumble = true,
        StumbleB = true,
        StumbleLonger = true,
        PushedBack1 = true,
        PushedBack2 = true
    }
    local seen, groups = {}, {}
    local seenForces, mutedForces = {}, {}
    local observedStatus = nil
    local lastTackleAt = -math.huge
    local lastTackleName = nil
    local eventHints = {}
    local remoteConnections = {}
    local remoteGeneration = 0
    local movementClock = 0
    local function restoreTracks()
        for track, old in pairs(trackSpeeds) do
            pcall(function()
                if track.IsPlaying and track.Speed == old.applied then
                    track:AdjustSpeed(old.speed)
                end
            end)
            trackSpeeds[track] = nil
        end
    end

    local function restoreNegatives()
        for item, original in pairs(negativeValues) do
            pcall(function()
                if item.Parent and item.Value == 0 then
                    item.Value = original
                end
            end)
            negativeValues[item] = nil
        end
    end

    local function restoreForces()
        for force, original in pairs(mutedForces) do
            pcall(function()
                if force.Parent and force.MaxForce.X == 0 and force.MaxForce.Y == 0 and force.MaxForce.Z == 0 then
                    force.MaxForce = original
                end
            end)
            mutedForces[force] = nil
        end
    end

    local function playContext()
        if not alive() or not player or not player:FindFirstChild('InPlay') then
            return nil
        end
        local started = storage:FindFirstChild('hasGameStarted')
        if started and started:IsA('BoolValue') and not started.Value then
            return nil
        end
        for _, name in ipairs({ 'gameStarting', 'playResetting', 'EndScreen', 'ActivePenalty', 'Shootout', 'FinalShootout', 'FinalShootoutF' }) do
            if storage:FindFirstChild(name) then
                return nil
            end
        end
        if not workspace.CurrentCamera or workspace.CurrentCamera.CameraType ~= Enum.CameraType.Custom then
            return nil
        end
        local ch = player.Character
        local hum = ch and ch:FindFirstChildOfClass('Humanoid')
        local status = ch and ch:FindFirstChild('Status')
        if not hum or not status or hum.Health <= 0 then
            return nil
        end
        for _, name in ipairs({ 'ThrowIn', 'TakingPen', 'TakingSetPiece', 'NoMovement', 'NoSpeedTemp' }) do
            if status:FindFirstChild(name) then
                return nil
            end
        end
        return hum, status, ch:FindFirstChild('HumanoidRootPart')
    end

    local function resetContext()
        restoreTracks()
        restoreNegatives()
        restoreForces()
        seen = {}
        groups = {}
        seenForces = {}
        observedStatus = nil
        lastTackleAt = -math.huge
        lastTackleName = nil
        eventHints = {}
    end

    local function recoveryMultiplier()
        return recoveryEnabled and math.clamp(tonumber(recoverySlider and recoverySlider.Value) or 1, 1, 5) or 1
    end

    local function stopRemoteObservers()
        remoteGeneration = remoteGeneration + 1
        disconnectAll(remoteConnections)
        eventHints = {}
    end

    local function observeRemotes()
        stopRemoteObservers()
        local token = remoteGeneration
        task.defer(function()
            if token ~= remoteGeneration or not alive() or not (recoveryEnabled or slowEnabled) then
                return
            end
            local ok, keyService = pcall(function()
                local packages = storage:FindFirstChild('Packages')
                local knitModule = packages and packages:FindFirstChild('Knit')
                if not knitModule then
                    return nil
                end
                return require(knitModule).GetService('KeyHandlerService')
            end)
            if not ok or not keyService or token ~= remoteGeneration then
                return
            end
            for _, name in ipairs({ 'Stumble', 'Pushback' }) do
                local found, event = pcall(function()
                    return keyService:GetKey(name)
                end)
                if found and event then
                    local connected, conn = pcall(function()
                        return event.OnClientEvent:Connect(function(a, b)
                            if token ~= remoteGeneration or not alive() then
                                return
                            end
                            local duration
                            if name == 'Stumble' then
                                duration = math.max(0,(tonumber(a) or .7) - .05)
                            else
                                duration = tonumber(b) or .5
                            end
                            if duration > 0 and duration <= 5 then
                                eventHints[name] = {
                                    at = movementClock,
                                    duration = duration,
                                    character = player.Character
                                }
                            end
                        end)
                    end)
                    if connected and conn then
                        remoteConnections[#remoteConnections + 1] = conn
                    end
                end
            end
        end)
    end

    local function trackInfo(hum, mult)
        local animator = hum:FindFirstChildOfClass('Animator')
        local best, playing = nil, {}
        if animator then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                local animation = track.Animation
                local name = animation and animation.Name
                if name and recoveryNames[name] and track.Speed > 0 then
                    playing[track] = true
                    local old = trackSpeeds[track]
                    if not old or track.Speed ~= old.applied then
                        old = { speed = track.Speed }
                        trackSpeeds[track] = old
                    end
                    local base = old.speed
                    if stunTracks[name] then
                        local duration
                        if name == 'Stumble' or name == 'StumbleB' or name == 'StumbleLonger' then
                            duration = math.max(0, .7 / base - .05)
                        elseif name == 'PushedBack1' or name == 'PushedBack2' then
                            duration = .5
                        end
                        if duration then
                            local hint = eventHints[name:find('Stumble', 1, true) and 'Stumble' or 'Pushback']
                            if hint and hint.character == player.Character and movementClock - hint.at <= .35 then
                                duration = hint.duration
                            end
                            if duration > 0 and duration <= 5 then
                                best = { name = name, duration = duration }
                            end
                        end
                    else
                        lastTackleAt = movementClock
                        lastTackleName = name
                    end
                    old.applied = base * mult
                    if track.Speed ~= old.applied then
                        track:AdjustSpeed(old.applied)
                    end
                end
            end
        end
        for track in pairs(trackSpeeds) do
            if not playing[track] then
                trackSpeeds[track] = nil
            end
        end
        return best
    end

    local function classify(status, stun)
        if stun then
            return stun
        end
        if status:FindFirstChild('SlideTackleActive') and not status:FindFirstChild('SlideTackleAnim') then
            return { name = 'SlideMiss', duration = .6 }
        end
        if lastTackleName == 'RoughTackle' and movementClock - lastTackleAt <= .15 and status:FindFirstChild('SlideTackleAnim') then
            return { name = 'RoughTackle', duration = 1.25 }
        end
        return nil
    end

    local function processMovement(dt)
        movementClock = movementClock + dt
        local hum, status, root = playContext()
        if not hum then
            if observedStatus then
                resetContext()
            end
            return
        end
        if observedStatus ~= status then
            local hints = eventHints
            resetContext()
            observedStatus = status
            for name, hint in pairs(hints) do
                if hint.character == player.Character and movementClock - hint.at <= .35 then
                    eventHints[name] = hint
                end
            end
        end
        local mult = recoveryMultiplier()
        local stun = trackInfo(hum, mult)
        local children = status:GetChildren()
        local forces = {}
        if root then
            for _, force in ipairs(root:GetChildren()) do
                if force:IsA('BodyVelocity') then
                    local max = force.MaxForce
                    if seenForces[force] or (max and max.X == 50000 and max.Y == 0 and max.Z == 50000) then
                        forces[force] = true
                        if not seenForces[force] then
                            seenForces[force] = { at = movementClock }
                        end
                    end
                end
            end
        end
        for force in pairs(seenForces) do
            if not forces[force] then
                seenForces[force] = nil
                mutedForces[force] = nil
            end
        end
        local newKnockdowns = {}
        local present = {}
        for _, item in ipairs(children) do
            present[item] = true
            local name = item.Name
            if not seen[item] then
                seen[item] = { at = movementClock, name = name }
            end
            local info = seen[item]
            if info.name ~= name then
                info.name = name
                info.at = movementClock
            end
            if name == 'Knockdown' and item:IsA('Folder') and not info.group and movementClock - info.at <= .15 then
                newKnockdowns[#newKnockdowns + 1] = item
            end
            if slowEnabled and name == 'SpeedBoost' and (item:IsA('NumberValue') or item:IsA('IntValue')) then
                if item.Value < 0 then
                    negativeValues[item] = item.Value
                    item.Value = 0
                end
            end
        end
        for item in pairs(seen) do
            if not present[item] then
                seen[item] = nil
                negativeValues[item] = nil
            end
        end
        local kind = classify(status, stun)
        if not kind and slowEnabled and not recoveryEnabled then
            kind = { name = 'KnockdownOnly', duration = 0 }
        end
        if kind then
            for _, item in ipairs(newKnockdowns) do
                local info = seen[item]
                if info then
                    local group = {
                        anchor = item,
                        at = info.at,
                        duration = kind.duration,
                        name = kind.name,
                        items = { [item] = true },
                        done = {},
                        forces = {}
                    }
                    info.group = group
                    groups[#groups + 1] = group
                end
            end
        end
        for i = #groups, 1, -1 do
            local group = groups[i]
            local age = movementClock - group.at
            local allowNoCharge = group.name ~= 'PushedBack1' and group.name ~= 'PushedBack2'
            local allowNoJump = group.name == 'SlideMiss' or group.name == 'RoughTackle'
            if age <= .12 and group.name ~= 'KnockdownOnly' then
                for _, item in ipairs(children) do
                    local info = seen[item]
                    local name = item.Name
                    if info and not info.group and item:IsA('Folder') and math.abs(info.at - group.at) <= .055
                        and (name == 'CameraLocked' or name == 'NoCharge' and allowNoCharge or name == 'NoJump' and allowNoJump) then
                        info.group = group
                        group.items[item] = true
                    end
                end
            end
            if age <= .12 and stunTracks[group.name] then
                for force in pairs(forces) do
                    local info = seenForces[force]
                    if info and not info.group and math.abs(info.at - group.at) <= .055 then
                        info.group = group
                        group.forces[force] = true
                    end
                end
            end
            for force in pairs(group.forces) do
                if root and force.Parent == root and not mutedForces[force] then
                    local due = group.duration / mult
                    local shorten = (recoveryEnabled and mult > 1) or (slowEnabled and not recoveryEnabled)
                    if slowEnabled and not recoveryEnabled then
                        due = 0
                    end
                    if shorten and age >= due then
                        local original = force.MaxForce
                        mutedForces[force] = original
                        force.MaxForce = Vector3.new(0, 0, 0)
                    end
                end
            end
            local remaining = 0
            for item in pairs(group.items) do
                if item.Parent == status and not group.done[item] then
                    local movementOnly = item == group.anchor
                    local due = group.duration / mult
                    local shorten = (recoveryEnabled and mult > 1) or (slowEnabled and not recoveryEnabled and movementOnly)
                    if slowEnabled and not recoveryEnabled and movementOnly then
                        due = 0
                    end
                    if shorten and age >= due then
                        group.done[item] = true
                        item:Destroy()
                    else
                        remaining = remaining + 1
                    end
                end
            end
            if (remaining == 0 and age > .12) or age > group.duration + .25 then
                table.remove(groups, i)
            end
        end
    end

    local function stopMovement()
        if movementConn then
            movementConn:Disconnect()
            movementConn = nil
        end
        stopRemoteObservers()
        resetContext()
    end

    local function refreshMovement()
        if not alive() then
            stopMovement()
            return
        end
        if not slowEnabled then
            restoreNegatives()
        end
        if not recoveryEnabled then
            restoreTracks()
        end
        if not slowEnabled and (not recoveryEnabled or recoveryMultiplier() == 1) then
            restoreForces()
        end
        if not recoveryEnabled and not slowEnabled then
            stopMovement()
            return
        end
        if movementConn then
            return
        end
        observeRemotes()
        local accumulated = 0
        movementConn = Run.Heartbeat:Connect(function(dt)
            accumulated = accumulated + dt
            if accumulated < .025 then
                return
            end
            local elapsed = accumulated
            accumulated = 0
            processMovement(elapsed)
        end)
    end
    recovery = registered('RecoveryMultiplier', 'Utility', 'Reduces recovery time.', function(on)
        recoveryEnabled = on
        refreshMovement()
    end)
    if recovery then
        recoverySlider = thefunny.option(recovery, 'Slider', { Name = 'Multiplier', Min = 1, Max = 5, Default = 1, Decimal = 10 })
    end
    slow = registered('NoSlow', 'Blatant', 'Reduces movement slowdowns.', function(on)
        slowEnabled = on
        refreshMovement()
    end)
    undo(function()
        recoveryEnabled = false
        slowEnabled = false
        stopMovement()
    end)

    local router = fsf.FSFNamecall
    local shotOn, multiOn = false, false
    local shotModule, multiModule
    local charAdded, charRemoving, worldAdded, worldRemoved, statusAdded, statusRemoved
    local activeStatus, activeBall, activeHandler
    local keyStatus, keyBall = 'AZURA_ShotTouchStatus', 'AZURA_MultiTouchBall'
    local function find(obj, name)
        return obj and obj.FindFirstChild(obj, name) or nil
    end

    local function contextValid()
        if not alive() or not find(player, 'InPlay') or not activeStatus or not activeHandler then
            return false
        end
        if activeStatus.Parent ~= player.Character then
            return false
        end
        local started = find(storage, 'hasGameStarted')
        if started and started:IsA('BoolValue') and not started.Value then
            return false
        end
        for _, name in ipairs({ 'gameStarting', 'playResetting', 'EndScreen', 'ActivePenalty', 'Shootout', 'FinalShootout', 'FinalShootoutF', 'KickDisable' }) do
            if find(storage, name) then
                return false
            end
        end
        for _, name in ipairs({ 'TakingPen', 'ThrowIn', 'TakingSetPiece', 'NoMovement', 'NoSpeedTemp', 'HasBall' }) do
            if find(activeStatus, name) then
                return false
            end
        end
        local hum = player.Character.FindFirstChildOfClass(player.Character, 'Humanoid')
        return hum and hum.Health > 0 and workspace.CurrentCamera and workspace.CurrentCamera.CameraType == Enum.CameraType.Custom
    end

    local function fromHandler()
        if type(getcallingscript) ~= 'function' then
            return false
        end
        local ok, caller = pcall(getcallingscript)
        return ok and caller == activeHandler
    end

    local function ownAirTouch()
        if not activeBall or activeBall.Parent ~= workspace then
            return false
        end
        local last = find(activeBall, 'lastKicked')
        local airborne = find(activeBall, 'inAir')
        local hum = player.Character.FindFirstChildOfClass(player.Character, 'Humanoid')
        return last and last.Value == player and airborne and airborne.Value == true and hum and hum.FloorMaterial == Enum.Material.Air
    end

    local function statusRule(target, method, args)
        if method ~= 'FindFirstChild' or target ~= activeStatus then
            return
        end
        local name = args[1]
        if not multiOn or name ~= 'KickCD' then
            return
        end
        if not fromHandler() or not contextValid() then
            return
        end
        if ownAirTouch() then
            return { Return = table.pack(nil) }
        end
    end

    local function ballRule(target, method, args)
        if not multiOn or method ~= 'FindFirstChild' or target ~= activeBall or args[1] ~= 'NoTapInFrames' then
            return
        end
        if fromHandler() and contextValid() and ownAirTouch() then
            return { Return = table.pack(nil) }
        end
    end

    local function clearRules()
        if router and type(router.Remove) == 'function' then
            router:Remove(keyStatus)
            router:Remove(keyBall)
        end
    end

    local function refreshRules()
        clearRules()
        activeStatus, activeBall, activeHandler = nil, nil, nil
        if not alive() or not multiOn then
            return true
        end
        local ch = player.Character
        activeStatus = find(ch, 'Status')
        local handler = find(ch, 'CharacterHandler')
        activeHandler = find(handler, 'ClientHandlerNew') or find(handler, 'ClientHandler')
        activeBall = find(workspace, 'ballStatus')
        if not activeStatus or not activeHandler then
            return true
        end
        local ok = router:Add(keyStatus, statusRule, { Object = activeStatus, Methods = { FindFirstChild = true } })
        if ok and multiOn and activeBall then
            ok = router:Add(keyBall, ballRule, { Object = activeBall, Methods = { FindFirstChild = true } })
        end
        if not ok then
            clearRules()
            return false
        end
        return true
    end

    local function disconnectRulesWatch()
        for _, c in pairs({ charAdded, charRemoving, worldAdded, worldRemoved, statusAdded, statusRemoved }) do
            c:Disconnect()
        end
        charAdded, charRemoving, worldAdded, worldRemoved, statusAdded, statusRemoved = nil, nil, nil, nil, nil, nil
    end

    local function watchCharacter(ch)
        if statusAdded then
            statusAdded:Disconnect()
            statusAdded = nil
        end
        if statusRemoved then
            statusRemoved:Disconnect()
            statusRemoved = nil
        end
        if ch then
            statusAdded = ch.DescendantAdded:Connect(function(o)
                if o.Name == 'Status' or o.Name == 'CharacterHandler' or o.Name == 'ClientHandler' or o.Name == 'ClientHandlerNew' then
                    refreshRules()
                end
            end)
            statusRemoved = ch.DescendantRemoving:Connect(function(o)
                if o == activeStatus or o == activeHandler then
                    clearRules()
                    activeStatus = nil
                    activeHandler = nil
                end
            end)
        end
    end

    local function updateRules(module)
        if not multiOn then
            disconnectRulesWatch()
            clearRules()
            return
        end
        if not router or type(router.Add) ~= 'function' or type(router.Remove) ~= 'function' or type(getcallingscript) ~= 'function' then
            notify('MultiTouch unavailable.')
            deactivate(module)
            return
        end
        if not charAdded then
            charAdded = player.CharacterAdded:Connect(function(ch)
                watchCharacter(ch)
                refreshRules()
            end)
            charRemoving = player.CharacterRemoving:Connect(function()
                watchCharacter(nil)
                clearRules()
                activeStatus = nil
                activeHandler = nil
            end)
            worldAdded = workspace.ChildAdded:Connect(function(o)
                if o.Name == 'ballStatus' then
                    refreshRules()
                end
            end)
            worldRemoved = workspace.ChildRemoved:Connect(function(o)
                if o == activeBall then
                    refreshRules()
                end
            end)
            watchCharacter(player.Character)
        end
        if not refreshRules() then
            notify('MultiTouch unavailable.')
            deactivate(module)
        end
    end
    local shotConnection, shotCharacter, shotEnvironment, shotProxy, shotOriginal, shotSession
    local shotStats = {
        State = 'disabled',
        Seen = 0,
        Redirected = 0,
        Skipped = 0,
        LastReason = 'none'
    }
    state.ShotDiagnostics = shotStats
    local function silentEnabled()
        local silent = (fsf.CustomModuleNames and fsf.CustomModuleNames.SilentAim)
            or (vape.Modules and vape.Modules.SilentAim) or (fsf.Modules and fsf.Modules.SilentAim)
        return silent and silent.Enabled == true
    end

    local function detachShot()
        if shotSession then
            shotSession.Active = false
        end
        if shotEnvironment and shotProxy and rawget(shotEnvironment, 'Kick') == shotProxy then
            pcall(function()
                shotEnvironment.Kick = shotOriginal
            end)
        end
        shotEnvironment, shotProxy, shotOriginal, shotSession = nil, nil, nil, nil
    end

    local function stopShotDirection()
        shotOn = false
        if shotConnection then
            shotConnection:Disconnect()
            shotConnection = nil
        end
        if shotCharacter then
            shotCharacter:Disconnect()
            shotCharacter = nil
        end
        detachShot()
        shotStats.State = 'disabled'
    end

    local function redirectShot(args)
        shotStats.Seen = shotStats.Seen + 1
        local function skip(reason)
            shotStats.Skipped = shotStats.Skipped + 1
            shotStats.LastReason = reason
            return args
        end
        if silentEnabled() then
            return skip('SilentAim active')
        end
        local charge = tonumber(args[5])
        if args[3] ~= false or not charge or charge <= 25 then
            return skip('not a charged shot')
        end
        local velocity, ball = args[1], args[2]
        if typeof(velocity) ~= 'Vector3' or typeof(ball) ~= 'Instance' or not ball:IsA('BasePart') then
            return skip('non-shot payload')
        end
        local camera = workspace.CurrentCamera
        if not camera then
            return skip('no camera')
        end
        local speed = velocity.Magnitude
        if speed <= 0 or speed ~= speed or speed == math.huge then
            return skip('invalid speed')
        end
        local look = camera.CFrame.LookVector
        args[1] = look * speed
        shotStats.Redirected = shotStats.Redirected + 1
        shotStats.LastReason = 'redirected'
        return args
    end

    local function attachShot()
        if not alive() or not shotOn then
            return
        end
        if silentEnabled() then
            shotStats.State = 'waiting for SilentAim'
            return
        end
        local ch = player.Character
        local folder = find(ch, 'CharacterHandler')
        local handler = find(folder, 'ClientHandler') or find(folder, 'ClientHandlerNew')
            or (ch and ch:FindFirstChild('ClientHandler', true))
        if not handler then
            shotStats.State = 'waiting for ClientHandler'
            return
        end
        local envfn = getsenv
        if type(envfn) ~= 'function' and type(getgenv) == 'function' then
            local ok, e = pcall(getgenv)
            if ok and type(e) == 'table' then
                envfn = e.getsenv
            end
        end
        if type(envfn) ~= 'function' then
            shotStats.State = 'getsenv unavailable'
            return
        end
        local ok, e = pcall(envfn, handler)
        if not ok or type(e) ~= 'table' then
            shotStats.State = 'waiting for script environment'
            return
        end
        local original = rawget(e, 'Kick')
        if e == shotEnvironment and original == shotProxy then
            shotStats.State = 'attached'
            return
        end
        if not original then
            shotStats.State = 'waiting for native Kick'
            return
        end
        local readable, fire = pcall(function()
            return original.FireServer
        end)
        if not readable or type(fire) ~= 'function' then
            shotStats.State = 'native Kick unavailable'
            return
        end
        detachShot()
        local session = { Active = true }
        local proxy = setmetatable({}, {
            __index = function(_, key)
                if key == 'FireServer' then
                    return function(_, ...)
                        if not session.Active or not alive() or not shotOn then
                            return fire(original, ...)
                        end
                        local args = table.pack(...)
                        local success, out = pcall(redirectShot, args)
                        if not success then
                            shotStats.LastReason = tostring(out)
                            out = args
                        end
                        return fire(original, table.unpack(out, 1, out.n))
                    end
                end
                return original[key]
            end,
            __newindex = function(_, key, value)
                pcall(function()
                    original[key] = value
                end)
            end,
            __tostring = function()
                return tostring(original)
            end
        })
        local installed = pcall(function()
            e.Kick = proxy
        end)
        if not installed or rawget(e, 'Kick') ~= proxy then
            session.Active = false
            shotStats.State = 'proxy install failed'
            return
        end
        shotEnvironment, shotProxy, shotOriginal, shotSession = e, proxy, original, session
        shotStats.State = 'attached'
    end

    local function startShotDirection()
        stopShotDirection()
        shotOn = true
        shotStats.Seen = 0
        shotStats.Redirected = 0
        shotStats.Skipped = 0
        shotStats.LastReason = 'none'
        attachShot()
        local elapsed = 0
        shotConnection = Run.Heartbeat:Connect(function(dt)
            if not alive() or not shotOn then
                return
            end
            elapsed = elapsed + dt
            if elapsed >= .5 then
                elapsed = 0
                attachShot()
            end
        end)
        shotCharacter = player.CharacterAdded:Connect(function()
            detachShot()
            attachShot()
        end)
    end
    shotModule = registered('NoShotRestrictions', 'Blatant', 'Allows your shots to go in any direction', function(on)
        if on then
            startShotDirection()
        else
            stopShotDirection()
        end
    end)
    undo(stopShotDirection)
    multiModule = registered('MultiTouch', 'Blatant', 'Allows faster consecutive touches in the air.', function(on)
        multiOn = on
        updateRules(multiModule)
    end)
    undo(function()
        multiOn = false
        disconnectRulesWatch()
        clearRules()
    end)
end

local function installVisualDefaults()
    local cache = shared.__AZURAVisualDefaults
    if type(cache) ~= 'table' or cache.Vape ~= vape then
        cache = { Vape = vape, Applied = setmetatable({}, { __mode = 'k' }) }
        shared.__AZURAVisualDefaults = cache
    end
    local colors = {
        dark = { 0.75, 0.70, 0.57 },
        line = { 0.75, 0.61, 0.74 },
        marker = { 0.78, 0.54, 0.82 },
        text = { 0.76, 0.42, 0.88 },
        navy = { 0.70, 0.72, 0.36 },
        fade = { 0.70, 0.72, 0.47 },
    }
    local function normal(s)
        return tostring(s or ''):lower():gsub('[^%w]', '')
    end
    local targets = {
        ballesp = { highlightcolor = 'dark' },
        trajectories = { linecolor = 'line', landingcolor = 'marker' },
        skillesp = { color = 'text' },
        offsides = { linecolor = 'line' },
        breadcrumbs = { fadein = 'line', fadeout = 'fade' },
        chinahat = { hatcolor = 'dark' },
        clock = { color = 'navy' }, fps = { color = 'navy' }, keystrokes = { color = 'navy' },
        memory = { color = 'navy' }, ping = { color = 'navy' }, speedmeter = { color = 'navy' },
        backtrack = { ballcolor = 'dark', playercolor = 'line' },
        silentaim = { circlecolor = 'line' }, aimassist = { circlecolor = 'line' },
    }
    local generic = { esp = true, chams = true, nametags = true, nametag = true, tracers = true,
        balltrail = true, balltracer = true, trail = true, trails = true, visualconnections = true }
    local ordinary = { color = 'line', playercolor = 'line', ballcolor = 'dark',
        fillcolor = 'dark', outlinecolor = 'line', linecolor = 'line', boxcolor = 'line',
        tracercolor = 'line', textcolor = 'text', highlightcolor = 'dark',
        backgroundcolor = 'navy', trailcolor = 'line', fadein = 'line', fadeout = 'fade' }
    local report = { Applied = {}, Errors = {}, PreviouslyApplied = 0 }
    state.VisualDefaults = report
    local seenModules, seenOptions = {}, {}
    local function visit(name, module)
        if type(module) ~= 'table' or seenModules[module] then
            return
        end
        local key = normal(name)
        local map = targets[key] or (generic[key] and ordinary)
        if not map then
            return
        end
        seenModules[module] = true
        local function apply(optionName, option)
            if type(option) ~= 'table' or seenOptions[option] then
                return
            end
            local style = map[normal(optionName)] or map[normal(option.Name)]
            if not style or (option.Type ~= 'ColorSlider' and option.Type ~= 'ColorPicker')
                or type(option.SetValue) ~= 'function' then
                    return
                end
            seenOptions[option] = true
            if cache.Applied[option] then
                report.PreviouslyApplied = report.PreviouslyApplied + 1
                return
            end
            local p = colors[style]
            local ok, err = pcall(function()
                if option.Rainbow == true and type(option.Toggle) == 'function' then
                    option:Toggle()
                end
                option:SetValue(p[1], p[2], p[3], option.Opacity)
            end)
            local label = tostring(name) .. ' / ' .. tostring(option.Name or optionName)
            if ok then
                cache.Applied[option] = true
                report.Applied[#report.Applied + 1] = label
            else
                report.Errors[#report.Errors + 1] = label .. ': ' .. tostring(err)
            end
        end
        local groups = {}
        local function walk(options)
            if type(options) ~= 'table' or groups[options] then
                return
            end
            groups[options] = true
            for k, opt in pairs(options) do
                if type(opt) == 'table' then
                    if opt.Type == 'SettingsGroup' then
                        walk(opt.Children)
                    elseif type(opt.Option) == 'table' then
                        local child = opt.Option
                        if child.Type == 'SettingsGroup' then
                            walk(child.Children)
                        else
                            apply(child.Name or k, child)
                        end
                    else
                        apply(opt.Name or k, opt)
                    end
                end
            end
        end
        walk(module.Options)
    end

    local function registry(modules)
        if type(modules) ~= 'table' then
            return
        end
        for name, module in pairs(modules) do
            visit(type(name) == 'string' and name or (type(module) == 'table' and module.Name), module)
        end
    end
    registry(vape.Modules)
    registry(vape.Legit and vape.Legit.Modules)
    registry(fsf.Modules)
    registry(fsf.CustomModuleNames)
    return report
end

local function installCape()
    local cape = vape.Legit and vape.Legit.Modules and vape.Legit.Modules.Cape
    assert(type(cape) == 'table', 'Native Cape unavailable')
    local texture = cape.Options and cape.Options.Texture
    local stockImage = 'rbxassetid://14637958134'
    local stockColor = Color3.new()
    local legacyPaths = {
        'newvape/assets/azura/cape.png',
        'newvape/assets/azura/AZURA_v36_cape.png',
        'newvape/assets/azura/AZURA_v37_cape.png',
        'AZURA_assets/AZURA_v36_cape.png',
        'AZURA_assets/AZURA_v37_cape.png'
    }
    local legacyNames, legacyIds, legacyParts = {}, {}, {}
    local function normalize(value)
        if type(value) ~= 'string' then
            return ''
        end
        return (value:gsub('\\', '/'):lower():gsub('^rbxasset://', ''):gsub('^%./', ''))
    end
    for _, oldPath in ipairs(legacyPaths) do
        legacyNames[normalize(oldPath)] = true
        local register = getcustomasset or getsynasset
        if type(register) == 'function' and type(isfile) == 'function' then
            local ok, id = pcall(function()
                if isfile(oldPath) then
                    return register(oldPath)
                end
            end)
            if ok and type(id) == 'string' and id ~= '' then
                legacyIds[id] = true
            end
        end
    end
    local function isAzuraTexture(value)
        if type(value) ~= 'string' then
            return false
        end
        local normalized = normalize(value)
        if legacyNames[normalized] or legacyIds[value] then
            return true
        end
        return normalized:match('azura_assets/azura_v%d+_cape%.png$') ~= nil
            or normalized:match('newvape/assets/azura/azura_v%d+_cape%.png$') ~= nil
            or normalized:match('newvape/assets/azura/cape%.png$') ~= nil
    end
    local function resetLegacyTexture()
        if type(texture) ~= 'table' or type(texture.SetValue) ~= 'function' or not isAzuraTexture(texture.Value) then
            return false
        end
        local camera = workspace.CurrentCamera
        if cape.Enabled and camera then
            for _, part in ipairs(camera:GetChildren()) do
                if part:IsA('Part') and part.Size == Vector3.new(2, 4, 0.1) then
                    local surface = part:FindFirstChildOfClass('SurfaceGui')
                    local image = surface and surface:FindFirstChildOfClass('ImageLabel')
                    if image and surface.Adornee == part then
                        legacyParts[part] = true
                    end
                end
            end
        end
        local ok, err = pcall(texture.SetValue, texture, '')
        if not ok or texture.Value ~= '' then
            state.CapeMigrationError = tostring(ok and 'Native texture did not reset' or err)
            return false
        end
        state.CapeMigrationError = nil
        state.CapeLegacyTextureReset = true
        if vape.Loaded == true and type(vape.Save) == 'function' then
            pcall(vape.Save, vape)
        end
        return true
    end
    state.ResetCapeTexture = resetLegacyTexture
    resetLegacyTexture()
    local asset, path = loadAzuraImage('cape.png', decodeAzuraImage(EmbeddedAssets.cape()))
    legacyIds[asset] = true
    legacyNames[normalize(path)] = true

    local player = game:GetService('Players').LocalPlayer
    local white = Color3.new(1, 1, 1)
    local size = Vector3.new(2, 4, 0.1)
    local patches = {}
    local connections = {}
    local cameraConnection
    local queued = false
    local stopped = false

    local function apply(part)
        if stopped or not alive() or not cape.Enabled or not part:IsA('Part') then
            return
        end
        if not part.Parent or not part.Parent:IsA('Camera') or part.Size ~= size then
            return
        end
        if not part.Massless or part.CanCollide or part.CanQuery or part.CastShadow then
            return
        end

        local motor = part:FindFirstChildOfClass('Motor6D')
        local character = player.Character
        if not motor or motor.Part0 ~= part or not motor.Part1 or not character then
            return
        end
        if not motor.Part1:IsDescendantOf(character) then
            return
        end

        local surface = part:FindFirstChildOfClass('SurfaceGui')
        local image = surface and surface:FindFirstChildOfClass('ImageLabel')
        if not image or surface.Adornee ~= part or image.Size ~= UDim2.fromScale(1, 1) then
            return
        end

        if not patches[part] or patches[part].Label ~= image or image.Image ~= asset then
            local legacy = legacyParts[part] or isAzuraTexture(image.Image)
            patches[part] = {
                Label = image,
                Image = legacy and stockImage or image.Image,
                ImageColor = legacy and white or image.ImageColor3,
                PartColor = legacy and stockColor or part.Color
            }
            legacyParts[part] = nil
        end

        if image.Image ~= asset then
            image.Image = asset
        end
        if image.ImageColor3 ~= white then
            image.ImageColor3 = white
        end
        if part.Color ~= white then
            part.Color = white
        end
    end

    local function sweep()
        if stopped or not alive() then
            return
        end
        resetLegacyTexture()
        for part in pairs(legacyParts) do
            if not part.Parent then
                legacyParts[part] = nil
            end
        end
        for part in pairs(patches) do
            if not part.Parent then
                patches[part] = nil
            elseif not cape.Enabled then
                pcall(function()
                    part:Destroy()
                end)
                patches[part] = nil
            end
        end
    end

    local function scan()
        if stopped or not alive() then
            return
        end
        sweep()
        if not cape.Enabled then
            return
        end
        local camera = workspace.CurrentCamera
        if not camera then
            return
        end
        for _, part in ipairs(camera:GetChildren()) do
            pcall(apply, part)
        end
    end

    local function queueScan()
        if stopped or queued then
            return
        end
        queued = true
        task.defer(function()
            queued = false
            scan()
        end)
    end

    local function retryScan()
        queueScan()
        task.delay(0.15, scan)
        task.delay(0.6, scan)
    end

    local function watchCamera()
        if stopped or not alive() then
            return
        end
        if cameraConnection then
            cameraConnection:Disconnect()
            cameraConnection = nil
        end
        local camera = workspace.CurrentCamera
        if camera then
            cameraConnection = camera.DescendantAdded:Connect(function(object)
                if object:IsA('Motor6D') or object:IsA('SurfaceGui') or object:IsA('ImageLabel') then
                    queueScan()
                end
            end)
        end
        retryScan()
    end

    state.CapeSweep = sweep
    undo(function(coreTeardown)
        stopped = true
        resetLegacyTexture()
        state.ResetCapeTexture = nil
        state.CapeSweep = nil
        if cameraConnection then
            pcall(function()
                cameraConnection:Disconnect()
            end)
            cameraConnection = nil
        end
        disconnectAll(connections)
        for part, record in pairs(patches) do
            if coreTeardown or not cape.Enabled then
                pcall(function()
                    part:Destroy()
                end)
            else
                pcall(function()
                    local image = record.Label
                    if image.Parent and image.Image == asset then
                        image.Image = record.Image
                        image.ImageColor3 = record.ImageColor
                    end
                end)
                pcall(function()
                    if part.Parent and part.Color == white then
                        part.Color = record.PartColor
                    end
                end)
            end
        end
        table.clear(patches)
        table.clear(legacyParts)
    end)

    connections[#connections + 1] = workspace:GetPropertyChangedSignal('CurrentCamera'):Connect(watchCamera)
    connections[#connections + 1] = player.CharacterAdded:Connect(retryScan)
    watchCamera()
    scan()
    state.CapeAsset = path
end

local function installConfig(migration)
    local http = game:GetService('HttpService')
    local locations = {
        {
            Main = 'AZURA.txt',
            Pending = 'AZURA_pending.txt',
            Backup = 'AZURA_backup.txt'
        },
        {
            Main = 'newvape/profiles/AZURA.txt',
            Pending = 'newvape/profiles/AZURA_pending.txt',
            Backup = 'newvape/profiles/AZURA_backup.txt'
        },
    }
    local legacy = { 'AZURA.json', 'AZURA.json.tmp', 'AZURA.json.bak' }
    local active = locations[1]
    local scope = tostring(game.GameId)
    local report = {
        Path = active.Main,
        Errors = {},
        Failed = {},
        Status = 'initializing'
    }
    state.Config = report
    local fileAPI = type(readfile) == 'function' and type(writefile) == 'function' and type(isfile) == 'function'
    local function readCandidate(file)
        local existsOK, exists = pcall(isfile, file)
        if not existsOK or not exists then
            return nil, false
        end
        local ok, raw = pcall(readfile, file)
        if not ok or type(raw) ~= 'string' or #raw > 4194304 then
            return nil, true
        end
        local decodedOK, data = pcall(http.JSONDecode, http, raw)
        if not decodedOK or type(data) ~= 'table' or data.Version ~= 1
            or type(data.Generation) ~= 'number' or data.Generation < 0
            or data.Generation % 1 ~= 0 or type(data.Games) ~= 'table' then
            return nil, true
        end
        for _, snapshot in pairs(data.Games) do
            if type(snapshot) ~= 'table' then
                return nil, true
            end
            for key, entry in pairs(snapshot) do
                if type(key) ~= 'string' or type(entry) ~= 'table' then
                    return nil, true
                end
            end
        end
        return { Data = data, Raw = raw, File = file }, true
    end

    local function newest()
        local best, existing = nil, false
        local function consider(file, location)
            local candidate, exists = readCandidate(file)
            existing = existing or exists
            if candidate and (not best or candidate.Data.Generation > best.Data.Generation) then
                candidate.Location = location
                best = candidate
            end
        end
        for _, location in ipairs(locations) do
            consider(location.Main, location)
        end
        for _, location in ipairs(locations) do
            consider(location.Pending, location)
        end
        for _, location in ipairs(locations) do
            consider(location.Backup, location)
        end
        for _, file in ipairs(legacy) do
            consider(file, nil)
        end
        return best, existing
    end
    local best, existing
    if fileAPI then
        best, existing = newest()
    end
    if best and best.Location then
        active = best.Location
    end
    report.Path = active.Main
    local blocked = existing and not best
    local existingSnapshot = best and best.Data.Games[scope]
    local saved = type(existingSnapshot) == 'table' and table.clone(existingSnapshot) or {}
    if type(migration) == 'table' then
        for key, entry in pairs(migration) do
            saved[key] = entry
        end
    end
    ConfigCodec.restore(saved, report, state.OwnedModules)
    local lighting = state.AzuraLighting
    local lightingSaved = saved['module/AzuraLighting']
    if lighting and (type(lightingSaved) ~= 'table' or type(lightingSaved.Enabled) ~= 'boolean') and not lighting.Enabled then
        local ok, err = pcall(lighting.Toggle, lighting)
        if not ok then
            report.Errors[#report.Errors + 1] = 'AzuraLighting default: ' .. tostring(err)
        end
    end
    if not fileAPI or blocked then
        report.Status = blocked and 'All existing config copies invalid; originals preserved' or 'Executor file API unavailable'
        return
    end
    report.Status = best and ('Loaded ' .. best.File) or 'New configuration'
    local saving, stopped = false, false
    local function verifiedWrite(file, data)
        local ok, err = pcall(writefile, file, data)
        assert(ok, 'Write failed for ' .. file .. ': ' .. tostring(err))
        local readOK, result = pcall(readfile, file)
        assert(readOK and result == data, 'Read-back verification failed for ' .. file)
    end

    local function commit(location, latest, raw, generation)
        if latest then
            verifiedWrite(location.Backup, latest.Raw)
        end
        verifiedWrite(location.Pending, raw)
        verifiedWrite(location.Main, raw)
        local check = readCandidate(location.Main)
        assert(check and check.Data.Generation == generation, 'Committed configuration failed validation: ' .. location.Main)
        if type(delfile) == 'function' then
            pcall(delfile, location.Pending)
        end
    end

    local function save(force)
        if saving or stopped or state.Initializing or state.CoreUninjecting or not alive() then
            return false
        end
        saving = true
        local ok, err = pcall(function()
            local latest, hasFiles = newest()
            assert(latest or not hasFiles, 'No valid configuration copy; refusing to overwrite files')
            local old = latest and latest.Data or {
                Version = 1,
                Generation = 0,
                Games = {}
            }
            local base = table.clone(old.Games[scope] or {})
            for key, entry in pairs(saved) do
                base[key] = entry
            end
            local snapshot, skipped = ConfigCodec.capture(base, report.Failed)
            report.SkippedRecords = skipped
            if latest and latest.File == active.Main and not force and ConfigCodec.equal(snapshot, old.Games[scope]) then
                report.Status = 'Saved (no changes)'
                return
            end
            local data = {
                Version = 1,
                Generation = old.Generation + 1,
                Games = table.clone(old.Games)
            }
            data.Games[scope] = snapshot
            local raw = http:JSONEncode(data)
            assert(#raw <= 4194304, 'Configuration exceeds maximum size')
            local committed, err = pcall(commit, active, latest, raw, data.Generation)
            if not committed then
                local alternate = active == locations[1] and locations[2] or locations[1]
                local fallbackOK, fallbackError = pcall(commit, alternate, latest, raw, data.Generation)
                assert(fallbackOK, tostring(err) .. ' | Fallback: ' .. tostring(fallbackError))
                active = alternate
            end
            report.Path = active.Main
            report.Generation = data.Generation
            report.Status = 'Saved'
            saved = snapshot
        end)
        saving = false
        if not ok then
            report.Status = 'Save failed; recovery copies retained'
            report.LastError = tostring(err)
        else
            report.LastError = nil
        end
        return ok, err
    end
    state.SaveConfig = save
    undo(function()
        stopped = true
        state.SaveConfig = nil
    end)
    task.spawn(function()
        task.wait(2)
        while alive() and not stopped do
            save(false)
            task.wait(8)
        end
    end)
end

local function cleanup(coreTeardown)
    if state.Cleaning then
        return false, 'cleanup already running'
    end
    if state.Disposed then
        return true
    end
    if not coreTeardown and type(state.SaveConfig) == 'function' then
        pcall(state.SaveConfig, false)
    end
    state.Cleaning = true
    state.Status = 'unloading'
    local errors = {}
    for i = #globalUndo, 1, -1 do
        local ok, err = pcall(globalUndo[i], coreTeardown == true)
        if not ok then
            errors[#errors + 1] = tostring(err)
        end
    end
    table.clear(globalUndo)
    if not coreTeardown then
        local success, ok, err = pcall(removeOwned, state, state.OwnedModules)
        if not success or not ok then
            errors[#errors + 1] = tostring(success and err or ok)
        end
    else
        for _, entry in pairs(state.OwnedModules) do
            if entry.Maid and type(entry.Maid.Destroy) == 'function' then
                pcall(entry.Maid.Destroy, entry.Maid)
            end
        end
        local dependency = shared.__AZURAOwnedApplier
        if type(dependency) == 'table' and dependency.Vape == vape and dependency.FSF == fsf then
            pcall(dependency.Release)
            if shared.__AZURAOwnedApplier == dependency then
                shared.__AZURAOwnedApplier = nil
            end
        end
        local cache = shared.__AZURAVisualDefaults
        if type(cache) == 'table' and cache.Vape == vape then
            shared.__AZURAVisualDefaults = nil
        end
    end
    state.Cleaning = false
    state.Initializing = false
    state.Status = #errors == 0 and 'unloaded' or 'cleanup failed'
    if #errors > 0 and not coreTeardown then
        state.CleanupError = table.concat(errors, '; ')
        return false, state.CleanupError
    end
    state.Disposed = true
    if #errors > 0 then
        state.CleanupError = table.concat(errors, '; ')
    end
    if shared.azuraCosmetics == state then
        shared.azuraCosmetics = nil
    end
    table.clear(state.OwnedModules)
    if shared.azuraStartup == startup then
        startup.Status = state.Status
    end
    return true
end
state.Cleanup = cleanup
local hook = shared.__AZURACleanupHook
if type(hook) ~= 'table' or hook.Vape ~= vape then
    hook = { Vape = vape }
    shared.__AZURACleanupHook = hook
    local registered, reason = pcall(vape.Clean, vape, function()
        local current = shared.azuraCosmetics
        if current and current.Vape == hook.Vape and type(current.Cleanup) == 'function' then
            current.Cleanup(true)
        end
        if shared.__AZURACleanupHook == hook then
            shared.__AZURACleanupHook = nil
        end
    end)
    if not registered then
        state.CleanupHookError = tostring(reason)
        if shared.__AZURACleanupHook == hook then
            shared.__AZURACleanupHook = nil
        end
    end
end

local function installLifecycle()
    local original = vape.Uninject
    local wrapped
    local connections = {}
    local gui = vape.gui
    local function terminate()
        if state.Disposed or state.Cleaning then
            return
        end
        state.CoreUninjecting = true
        cleanup(true)
    end

    if type(original) == 'function' then
        wrapped = function(self, ...)
            if state.CoreUninjecting then
                return
            end
            if type(state.ResetCapeTexture) == 'function' then
                pcall(state.ResetCapeTexture)
            end
            if type(state.SaveConfig) == 'function' then
                pcall(state.SaveConfig, false)
            end
            state.CoreUninjecting = true
            if type(state.RestoreTheme) == 'function' then
                pcall(state.RestoreTheme)
            end
            if type(state.RestoreBranding) == 'function' then
                pcall(state.RestoreBranding)
            end
            local result = table.pack(pcall(original, self, ...))
            terminate()
            if not result[1] then
                state.NativeUnloadError = tostring(result[2])
                return
            end
            return table.unpack(result, 2, result.n)
        end
        vape.Uninject = wrapped
    end

    undo(function()
        disconnectAll(connections)
        if wrapped and vape.Uninject == wrapped then
            vape.Uninject = original
        end
    end)

    if typeof(gui) == 'Instance' then
        local ok, connection = pcall(function()
            return gui.Destroying:Connect(terminate)
        end)
        if ok then
            connections[#connections + 1] = connection
        end
    end

    local players = game:GetService('Players')
    connections[#connections + 1] = players.PlayerRemoving:Connect(function(player)
        if player == players.LocalPlayer then
            if type(state.SaveConfig) == 'function' then
                pcall(state.SaveConfig, false)
            end
            terminate()
        end
    end)

    task.spawn(function()
        while not state.Disposed and not state.Cleaning do
            task.wait(0.5)
            if state.Disposed or state.Cleaning then
                break
            end
            if not state.CoreUninjecting then
                if shared.vape ~= vape or shared.vapeuniversal ~= fsf or fsf.Destroyed
                    or shared.azuraCosmetics ~= state or (typeof(gui) == 'Instance' and not gui.Parent) then
                    terminate()
                    break
                end
                if type(state.CapeSweep) == 'function' then
                    pcall(state.CapeSweep)
                end
            end
        end
    end)
end

local lifecycleOK, lifecycleError = pcall(installLifecycle)
if not lifecycleOK then
    state.LifecycleError = tostring(lifecycleError)
end

local notificationOK, notificationError = pcall(installNotifications)
if not notificationOK then
    state.NotificationError = tostring(notificationError)
end
if not alive() then
    return state
end
local themeOK, themeError = pcall(installThemeLock)
if not themeOK then
    state.ThemeError = tostring(themeError)
    if type(state.RestoreTheme) == 'function' then
        pcall(state.RestoreTheme)
    end
end
local beforeGalaxy = #globalUndo
local galaxyOK, galaxyResult = pcall(installGalaxy)
if not galaxyOK then
    for i = #globalUndo, beforeGalaxy + 1, -1 do
        pcall(globalUndo[i])
        globalUndo[i] = nil
    end
    state.GalaxyError = tostring(galaxyResult)
end
if not alive() then
    return state
end
local brandingOK, brandingError = true, nil
do
    brandingOK, brandingError = pcall(function()
        if type(shared.azuraBranding) == 'function' then
            shared.azuraBranding()
        end
        local assets = EmbeddedAssets.branding()
        local vape = shared.vape
        assert(vape and shared.thefunny, 'Load Vape and VapeTikiMod first')
        local categories = assert(vape.Categories, 'Vape categories unavailable')
        local function image(parent, name)
            local obj = parent and parent:FindFirstChild(name)
            return obj and obj:IsA('ImageLabel') and obj or nil
        end
        local header = image(categories.Main and categories.Main.Object, 'VapeLogo')
        local watermark = image(categories['Text GUI'] and categories['Text GUI'].Children, 'Logo')
        local badge = image(header, 'V4Logo')
        local waterbadge = image(watermark, 'Logo2')
        assert(header and badge and watermark and waterbadge,
            'AZURA: unrecognized GUI layout; no images changed')

        local ids = {}
        local function u32(s, i)
            local a, b, c, d = string.byte(s, i, i + 3)
            return ((a * 256 + b) * 256 + c) * 256 + d
        end
        for _, asset in ipairs(assets) do
            local name, w, h, encoded = table.unpack(asset)
            local bytes = decodeAzuraImage(encoded)
            assert(#bytes >= 24 and bytes:sub(1, 8) == '\137PNG\r\n\26\n' and u32(bytes, 17) == w and u32(bytes, 21) == h,
                'AZURA: invalid asset ' .. name)
            ids[name] = loadAzuraImage(name, bytes)
        end

        local undo, connections = {}, {}
        local function set(obj, prop, value)
            local old = obj[prop]
            table.insert(undo, function()
                obj[prop] = old
            end)
            obj[prop] = value
        end

        local function replace(obj, id, lockWhite)
            set(obj, 'Image', id)
            if lockWhite then
                local white = Color3.new(1, 1, 1)
                set(obj, 'ImageColor3', white)
                local gradient = obj:FindFirstChildOfClass('UIGradient')
                if gradient then
                    set(gradient, 'Enabled', false)
                end
                table.insert(connections, obj:GetPropertyChangedSignal('ImageColor3'):Connect(function()
                    if alive() and obj.ImageColor3 ~= white then
                        obj.ImageColor3 = white
                    end
                end))
            end
        end

        local function cleanup()
            disconnectAll(connections)
            for i = #undo, 1, -1 do
                pcall(undo[i])
            end
            table.clear(undo)
            if state.RestoreBranding == cleanup then
                state.RestoreBranding = nil
            end
            if shared.azuraBranding == cleanup then
                shared.azuraBranding = nil
            end
        end
        local ok, err = pcall(function()
            replace(header, ids['guivape.png'], true)
            replace(badge, ids['guiv4.png'], true)
            replace(watermark, ids['textvape.png'], true)
            replace(waterbadge, ids['textv4.png'], true)
            for _, child in ipairs(watermark:GetChildren()) do
                if child.Name == 'Logo' and child:IsA('ImageLabel') then
                    replace(child, ids['textvape.png'], false)
                    local shadowBadge = image(child, 'Logo2')
                    if shadowBadge then
                        replace(shadowBadge, ids['textv4.png'], false)
                    end
                end
            end
        end)
        if not ok then
            cleanup()
            error(err)
        end
        shared.azuraBranding = cleanup
        state.RestoreBranding = cleanup
        return cleanup
    end)
end
if brandingOK and type(brandingError) == 'function' then
    undo(brandingError)
end
if not brandingOK then
    state.BrandingError = tostring(brandingError)
end
if not alive() then
    return state
end
local beforeSky = #globalUndo
local skyOK, skyResult = pcall(installSkybox)
if not skyOK then
    for i = #globalUndo, beforeSky + 1, -1 do
        pcall(globalUndo[i])
        globalUndo[i] = nil
    end
    state.SkyboxError = tostring(skyResult)
end
if not alive() then
    return state
end
local lightingOK, lightingError = pcall(installAzuraLighting)
if not lightingOK then
    state.LightingError = tostring(lightingError)
end
if not alive() then
    return state
end
local colorsOK, colorsError = pcall(installVisualDefaults)
if not colorsOK then
    state.VisualDefaultsError = tostring(colorsError)
end
if not alive() then
    return state
end
local featureOK, featureError = pcall(installFeatures)
if not featureOK then
    state.FeatureError = tostring(featureError)
end
if not alive() then
    return state
end
local capeOK, capeError = pcall(installCape)
if not capeOK then
    state.CapeError = tostring(capeError)
end
if not alive() then
    return state
end
local configOK, configError = pcall(installConfig, migrationSnapshot)
if not configOK then
    state.ConfigError = tostring(configError)

    local light = state.AzuraLighting
    if light and not light.Enabled then
        pcall(light.Toggle, light)
    end
end
state.Initializing = false
if lifecycleOK and themeOK and galaxyOK and brandingOK and skyOK and lightingOK and colorsOK and featureOK and notificationOK and capeOK and configOK then
    state.Status = 'ready'
else
    state.Status = 'partial'
end
startup.Status = state.Status
local message = state.Status == 'ready' and 'AZURA CLIENT LOADED!' or 'AZURA PARTIALLY LOADED'
local toastOK, toastError = pcall(vape.CreateNotification, vape, 'AZURA', message, 5, 'info')
if not toastOK then
    state.NotificationError = tostring(toastError)
end
return state
