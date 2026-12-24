import AudioToolbox
import CoreAudio
import ImageIO

final class Volume {
    var route:()->Void = {}
    var device:AudioDeviceID = 0
    let system = AudioObjectID(kAudioObjectSystemObject)
    var output = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
    var volume = AudioObjectPropertyAddress(mSelector:kAudioHardwareServiceDeviceProperty_VirtualMainVolume,mScope:kAudioDevicePropertyScopeOutput,mElement:0)
    var mute = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyMute,mScope:kAudioDevicePropertyScopeOutput,mElement:0)
    var changed: (Float)->Void = {_ in}
    func start() {
        AudioObjectAddPropertyListenerBlock(system,&output,.main){[weak self] _,_ in self?.bind()}
        bind()
    }
    func bind() {
        var size:UInt32 = 4
        guard AudioObjectGetPropertyData(system,&output,0,nil,&size,&device)==0 else{return}
        route()
    }
    func read(){
        var size:UInt32 = 4, muted:UInt32 = 0
        var v:Float = 0
        guard AudioObjectGetPropertyData(device,&volume,0,nil,&size,&v)==0 else{return}
        AudioObjectGetPropertyData(device,&mute,0,nil,&size,&muted)
        changed(muted == 1 ? 0 : v)
    }
}

struct Song {
    var title = "", artist = "", url = "", album = ""
    var playing = false, position = 0.0, duration = 0.0
    var rate = 1.0
    var caption = ""
    var mixedAudio=false, musicCategory=false
    var captionsOn = false
    var cueStart:Double?
    static func stamp(_ seconds:Double)->String {
        let n = Int(max(0,min(864000,seconds)))
        return String(format:"%d:%02d",n/60,n%60)
    }
    var sampledAt = ProcessInfo.processInfo.systemUptime
    var time:Double {clockTime}
}
extension Song {
    var playahMV:Bool {url.contains("/d44UTUSTYKU/") && abs(duration-506.701)<2}
    var clockTime:Double {position + (playing ? max(0,ProcessInfo.processInfo.systemUptime-sampledAt)*rate : 0)}
}
struct Cue:Decodable {
    let t:Double
    let end:Double
    let line:String
}
enum LyricClock {
    static func captionSheet(_ data:String, duration:Double)->[(Double,String)] {
        guard let raw=data.data(using:.utf8),raw.count<170000,
              let cues = try? JSONDecoder().decode([Cue].self,from:raw),cues.count>=4,cues.count<=700 else{return []}
        var out:[(Double,String)] = []
        var last = -1.0
        for c in cues {
            guard c.t>=0,c.end>c.t,c.end<=duration+2,c.t>=last else{return []}
            let line = c.line.replacingOccurrences(of:"<[^>]*>",with:"",options:.regularExpression).replacingOccurrences(of:"\n",with:" ").trimmingCharacters(in:.whitespaces)
            guard !line.isEmpty else{continue}
            if last>0 && c.t-last>1.5 {out.append((last,""))}
            out.append((c.t,String(line.prefix(220))))
            last = c.end
        }
        if last>0 {out.append((last,""))}
        return out
    }
    static func align(_ input:[(Double,String)],song:Song)->[(Double,String)] {
        if song.playahMV {return input.map{($0.0+7.9,$0.1)}}
        return input
    }
}

func parseLRC(_ source:String) -> [(Double,String)] {var map=[Double:[WordStamp]]();return parseLRC(source,&map)}
func parseLRC(_ source:String,_ map:inout [Double:[WordStamp]]) -> [(Double,String)] {
    var result:[(Double,String)] = []
    for line in source.components(separatedBy:.newlines) {
        var rest = line[...], times:[Double] = []
        while rest.first == "[", let end = rest.firstIndex(of:"]") {
            let parts = rest[rest.index(after:rest.startIndex)..<end].split(separator:":")
            if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {times.append(m*60+s)}
            rest = rest[rest.index(after:end)...]
        }
        let (clean,marks)=WordStamp.decode(String(rest))
        for t in times where t.isFinite && t>=0 {
            result.append((t,clean))
            if !marks.isEmpty {map[t]=marks}
        }
    }
    return result.sorted{$0.0 < $1.0}
}
let scriptSource = """
tell application "Spotify"
    if not running then return {}
    with timeout of 3 seconds
        set tr to current track
        return {name of tr, artist of tr, artwork url of tr, album of tr, player state is playing, player position, duration of tr}
    end timeout
end tell
"""
import Cocoa
import IOKit.ps

func battery() -> String {
    let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
    let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as NSArray
    for item in list {
        guard let d = IOPSGetPowerSourceDescription(info,item as CFTypeRef)?.takeUnretainedValue() as? [String:Any],
              let n = d["Current Capacity"] as? Int, let max = d["Max Capacity"] as? Int, max > 0 else { continue }
        return (d["Is Charging"] as? Bool == true ? "ϟ " : "") + "\(100*n/max)%"
    }
    return "—"
}

let chromeScript = """
tell application "Google Chrome"
    if not running then return {}
    set fallback to {}
    set selectedTab to {}
    with timeout of 3 seconds
        repeat with win in windows
            if mode of win is "normal" then
                set candidates to (every tab of win whose URL starts with "https://www.youtube.com/watch?" or URL starts with "https://music.youtube.com/watch?")
                repeat with candidate in candidates
                    set link to URL of candidate
                    set labelText to title of candidate
                    try
                        set infoText to execute candidate javascript "(() => {if(!['www.youtube.com','music.youtube.com'].includes(location.hostname))return '';let v=document.querySelector('video'),m=navigator.mediaSession.metadata;if(!v)return '';const player=document.querySelector('#movie_player'),vid=player?.getVideoData?.()?.video_id||document.querySelector('ytd-watch-flexy:not([hidden])')?.getAttribute('video-id')||'',art=m?.artwork?.find(a=>a.src.includes('i.ytimg.com/vi/')||a.src.includes('i.ytimg.com/vi_webp/'))?.src.split('/')[4]||'',category=player?.getPlayerResponse?.()?.microformat?.playerMicroformatRenderer?.category;const cc=document.querySelector('.ytp-subtitles-button')?.getAttribute('aria-pressed')==='true',active=Array.from(v.textTracks).find(t=>t.mode==='showing'&&t.activeCues?.length)?.activeCues[0],ad=!!v.closest('.ad-showing');return JSON.stringify({vid:vid,art:art,music:category==='Music',cc:cc||!!active,cueStart:active?.startTime,ad:ad,title:location.hostname=='www.youtube.com'?(document.querySelector('ytd-watch-metadata h1')?.innerText||m?.title||document.title):(m?.title||document.title),artist:m?.artist||'',playing:!v.paused&&!v.ended&&!v.seeking&&v.readyState>=3,position:v.currentTime,measuredMs:Date.now(),duration:Number.isFinite(v.duration)?v.duration:0,rate:v.playbackRate,caption:(active?.text||Array.from(document.querySelectorAll('.ytp-caption-segment')).map(x=>x.textContent).join(' ')).slice(0,200)})})()"
                        if infoText contains ("playing" & quote & ":true") then
                            if selectedTab is not {} then return selectedTab & {true}
                            set selectedTab to {link,labelText,infoText,id of candidate}
                        end if
                        if fallback is {} then set fallback to {link,labelText,infoText,id of candidate}
                    on error
                        if fallback is {} then set fallback to {link,labelText,"",id of candidate}
                    end try
                end repeat
            end if
        end repeat
    end timeout
    if selectedTab is not {} then return selectedTab
    return fallback
end tell
"""
func chromeSong(_ r:NSAppleEventDescriptor?) -> (Song,Bool,Int){
    guard let r,(r.numberOfItems == 4 || r.numberOfItems == 5),let link = r.atIndex(1)?.stringValue,
        let id = URLComponents(string:link)?.queryItems?.first(where:{$0.name=="v"})?.value,
        id.range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil else{return (Song(),true,0)}
    let json = r.atIndex(3)?.stringValue ?? ""
    let meta = (try? JSONSerialization.jsonObject(with:Data(json.utf8))) as? [String:Any]
    let raw = meta?["title"] as? String ?? r.atIndex(2)?.stringValue ?? ""
    let title = raw.replacingOccurrences(of:#"^\([0-9]+\)\s*"#,with:"",options:.regularExpression).replacingOccurrences(of:" - YouTube Music",with:"").replacingOccurrences(of:" - YouTube",with:"")
    for field in ["vid","art"] {
        if let vid=meta?[field] as? String,vid.count==11,vid != id {return (Song(),true,0)}
    }
    if meta?["ad"] as? Bool == true {return (Song(),true,0)}
    var s = Song(title:title,artist:meta?["artist"] as? String ?? "YouTube · Chrome",url:"https://i.ytimg.com/vi/\(id)/mqdefault.jpg",album:link.hasPrefix("https://music.youtube.com/") ? "ytmusic" : "",playing:meta?["playing"] as? Bool ?? false,position:meta?["position"] as? Double ?? 0,duration:meta?["duration"] as? Double ?? 0,rate:meta?["rate"] as? Double ?? 1,caption:meta?["caption"] as? String ?? "")
    // Anchor the playback clock at the JS sample, before Chrome scans other tabs.
    if s.playing, let ms=meta?["measuredMs"] as? Double {
        let age=Date().timeIntervalSince1970-ms/1000
        if (0...3).contains(age) {s.sampledAt -= age}
    }
    s.mixedAudio=r.numberOfItems==5 && r.atIndex(5)?.booleanValue==true
    s.musicCategory=meta?["music"] as? Bool ?? false
    s.captionsOn = meta?["cc"] as? Bool ?? false
    s.cueStart = meta?["cueStart"] as? Double
    return (s,meta != nil,Int(r.atIndex(4)?.stringValue ?? "") ?? 0)
}
// Read only cues already loaded by the player. Never enable or change a track.
func nativeCues(_ target:Int,_ song:Song)->[(Double,String)] {
    guard let token = song.url.split(separator:"/").dropLast().last,
        String(token).range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil else{return []}
    let source = """
    tell application "Google Chrome"
      with timeout of 2 seconds
        repeat with win in windows
          if mode of win is "normal" then
            repeat with t in (every tab of win whose URL starts with "https://www.youtube.com/watch?" or URL starts with "https://music.youtube.com/watch?")
              if (id of t as text) is "\(target)" then
              return execute t javascript "(()=>{if(!['www.youtube.com','music.youtube.com'].includes(location.hostname)||new URL(location.href).searchParams.get('v')!='\(token)')return '';const v=document.querySelector('video');const actual=document.querySelector('#movie_player')?.getVideoData?.()?.video_id||document.querySelector('ytd-watch-flexy:not([hidden])')?.getAttribute('video-id');if(!v||v.closest('.ad-showing')||(actual&&actual!='\(token)'))return '';let tr=Array.from(v.textTracks).find(x=>['captions','subtitles'].includes(x.kind)&&x.mode=='showing'&&x.cues&&x.cues.length>=4&&x.cues.length<=700);if(!tr)return '';return JSON.stringify(Array.from(tr.cues,c=>({t:c.startTime,end:c.endTime,line:(c.text||'').slice(0,220)})))})()"
              end if
            end repeat
          end if
        end repeat
      end timeout
    end tell
    """
    var err:NSDictionary?
    guard let json = NSAppleScript(source:source)?.executeAndReturnError(&err).stringValue else{return []}
    return LyricClock.captionSheet(json,duration:song.duration)
}

func chromeAction(_ command:String,_ tab:Int)->String {
    guard tab>0 else{return "missing"}
    let operation:String
    switch command {
    case "playpause":operation = "if(v.paused||v.ended){v.play();return 'play'}v.pause();return 'pause'"
    case "previous track":operation = "if(press(ytm?'ytmusic-player-bar .previous-button':'.ytp-prev-button'))return 'previous';if(!ytm&&playlist&&idx>0){playlist[idx-1].click();return 'previous'}v.currentTime=0;return 'restart'"
    case "next track":operation = "if(press(ytm?'ytmusic-player-bar .next-button':'.ytp-next-button'))return 'next';if(!ytm&&playlist&&idx>=0&&idx+1<playlist.length){playlist[idx+1].click();return 'next'}return 'absent'"
    default:
        guard command.hasPrefix("seek:"),let p = Double(command.dropFirst(5)),p.isFinite,p>=0 else{return "invalid"}
        operation = "v.currentTime=\(p);return 'seek'"
    }
    let js = """
    (()=>{const ytm=location.hostname==='music.youtube.com';if(!ytm&&location.hostname!=='www.youtube.com')return 'missing';const v=document.querySelector('video.html5-main-video')||document.querySelector('video');if(!v)return 'missing';const press=sel=>{let b=document.querySelector(sel);if(!b||b.disabled||b.getAttribute('aria-disabled')==='true'||b.getAttribute('aria-hidden')==='true'||getComputedStyle(b).display==='none')return false;b.click();return true};const playlist=Array.from(document.querySelectorAll('ytd-playlist-panel-video-renderer a#wc-endpoint'));const idx=playlist.findIndex(a=>a.closest('ytd-playlist-panel-video-renderer').hasAttribute('selected'));\(operation)})()
    """
    let code = """
    tell application "Google Chrome"
        with timeout of 3 seconds
            repeat with win in windows
                if mode of win is "normal" then
                    set candidates to (every tab of win whose URL starts with "https://www.youtube.com/watch?" or URL starts with "https://music.youtube.com/watch?")
                    repeat with candidate in candidates
                        if (id of candidate as text) is "\(tab)" then
                            return execute candidate javascript "\(js)"
                        end if
                    end repeat
                end if
            end repeat
        end timeout
    end tell
    return "missing"
    """
    var err:NSDictionary?
    return NSAppleScript(source:code)?.executeAndReturnError(&err).stringValue ?? "error"
}

final class TransportButton:NSButton {
    var hot = false
    var centerKey = false
    var accent = NSColor.white
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        trackingAreas.forEach{removeTrackingArea($0)}
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.inVisibleRect,.activeAlways,.mouseEnteredAndExited],owner:self,userInfo:nil))
    }
    override func mouseEntered(with event:NSEvent){hot=true;paint()}
    override func mouseExited(with event:NSEvent){hot=false;paint()}
    override func highlight(_ flag:Bool){
        super.highlight(flag)
        paint(flag)
    }
    func paint(_ pressed:Bool=false){
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.0 : 0.13
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        let shade = centerKey ? accent : NSColor.white
        let opacity:CGFloat = pressed ? 0.4 : hot ? (centerKey ? 0.32 : 0.17) : (centerKey ? 0.17 : 0)
        layer?.backgroundColor = shade.withAlphaComponent(opacity).cgColor
        layer?.cornerRadius = bounds.height/2
        layer?.borderWidth = centerKey || hot ? 0.65 : 0
        layer?.borderColor = shade.withAlphaComponent(0.24).cgColor
        CATransaction.commit()
        if duration>0 {
            let anim = CAKeyframeAnimation(keyPath:"transform.scale")
            anim.values = pressed ? [1,0.94,0.96] : [0.98,1.02,1]
            anim.duration = duration
            layer?.add(anim,forKey:"press")
        }
    }
    func symbol(_ name:String,_ label:String){
        let cfg = NSImage.SymbolConfiguration(pointSize:centerKey ? 16 : 14,weight:.semibold)
        image = NSImage(systemSymbolName:name,accessibilityDescription:label)?.withSymbolConfiguration(cfg)
        toolTip = label
        setAccessibilityLabel(label)
    }
}
func chromeAudible()->Bool {
    if #available(macOS 14.2,*) {
        var p = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyProcessObjectList,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        let sys = AudioObjectID(kAudioObjectSystemObject)
        var size:UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sys,&p,0,nil,&size)==0,size>0 else{return false}
        var ids = [UInt32](repeating:0,count:Int(size)/4)
        guard AudioObjectGetPropertyData(sys,&p,0,nil,&size,&ids)==0 else{return false}
        for id in ids {
            p.mSelector = kAudioProcessPropertyIsRunningOutput
            var active:UInt32 = 0
            size = 4
            guard AudioObjectGetPropertyData(id,&p,0,nil,&size,&active)==0,active != 0 else{continue}
            var bundle:Unmanaged<CFString>?
            p.mSelector = kAudioProcessPropertyBundleID
            size = UInt32(MemoryLayout<CFString>.size)
            if AudioObjectGetPropertyData(id,&p,0,nil,&size,&bundle)==0,let name = bundle?.takeRetainedValue() as String?, name.hasPrefix("com.google.Chrome"){return true}
        }
    }
    return false
}
func mediaKey(_ command:String) {
    let key = command == "playpause" ? 16 : command == "next track" ? 17 : 18
    for flag in [0xa00,0xb00] {
        NSEvent.otherEvent(with:.systemDefined,location:.zero,modifierFlags:NSEvent.ModifierFlags(rawValue:UInt(flag)),timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:0,context:nil,subtype:8,data1:(key<<16)|flag,data2:-1)?.cgEvent?.post(tap:.cghidEventTap)
    }
}
struct Backlight {
    typealias Get = @convention(c)(UInt32,UnsafeMutablePointer<Float>)->Int32
    typealias SetValue = @convention(c)(UInt32,Float)->Int32
    static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",RTLD_LAZY)
    static let get = handle.flatMap{dlsym($0,"DisplayServicesGetBrightness")}.map{unsafeBitCast($0,to:Get.self)}
    static let set = handle.flatMap{dlsym($0,"DisplayServicesSetBrightness")}.map{unsafeBitCast($0,to:SetValue.self)}
    static func current()->(UInt32,Float)? {
        guard let screen = NSScreen.screens.first(where:{$0.safeAreaInsets.top>0}),
              let d = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,CGDisplayIsBuiltin(d) != 0 else{return nil}
        var v:Float = 0
        guard get?(d,&v)==0,v.isFinite,(0...1).contains(v) else{return nil}
        return (d,v)
    }
}
struct MatchKey {
    let track:String, artist:String, auto:Bool, skip:Bool
    static func norm(_ s:String)->String {
        s.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"vi_VN")).lowercased().replacingOccurrences(of:"đ",with:"d").components(separatedBy:CharacterSet.alphanumerics.inverted).filter{!$0.isEmpty}.joined(separator:" ")
    }
    static func versions(_ s:String)->Set<String> {
        Set(norm(s).split(separator:" ").map(String.init)).intersection(["live","remix","acoustic","cover","slowed","reverb","instrumental","karaoke","nightcore","sped","lofi"])
    }
    init(_ s:Song,yt:Bool) {
        if s.url.contains("/NBT53a-UQGA/") && abs(s.duration-222)<2 {
            track = "Bạn Thân Em";artist = "Hữu Stream";auto = true;skip = false;return
        }
        if s.playahMV {track = "The Playah";artist = "SOOBIN";auto = true;skip = false;return}
        let full = Self.norm(s.title)
        let padded = " "+full+" "
        let video = ["vlog","podcast","tutorial","review","huong dan","bai giang","tin tuc","gameplay","trailer","reaction","phong van","documentary","lesson","unboxing","shorts","livestream","highlights","study with me","mix nhac","playlist","lien khuc","tap phim","phim ngan","bai hoc"]
        skip = yt && (video.contains{padded.contains(" "+$0+" ")} || s.duration>1200)
        let markers = ["official mv","mv","music video","lyrics","lyric","official audio","official video","remix","visualizer","audio official","official music video","lyric video"]
        let credits = s.title.range(of:#"(?i)[(\[]\s*(ft\.?|feat\.?|featuring)\s+[^)\]]+[)\]]"#,options:.regularExpression)
        let feature = s.title.contains(" | ") && (padded.contains(" ft ") || padded.contains(" feat ")) && !s.artist.isEmpty && full.contains(Self.norm(s.artist))
        let albumTrack = s.title.contains(" - ") && s.title.contains(" | ") && padded.contains(" album ") && !s.artist.isEmpty && full.hasPrefix(Self.norm(s.artist)+" ")
        let components=s.title.components(separatedBy:" | ").first!.replacingOccurrences(of:" – ",with:" - ").replacingOccurrences(of:" — ",with:" - ").components(separatedBy:" - ")
        let channel=" "+Self.norm(s.artist)+" "
        let credited = !s.artist.isEmpty && s.artist != "YouTube · Chrome" && components.count==2 && (45...900).contains(s.duration) && components.contains {
            let part=Self.norm($0)
            return part.count>=2 && channel.contains(" "+part+" ")
        }
        auto = !skip && !s.title.isEmpty && (!yt || credited || s.musicCategory || feature || albumTrack || (credits != nil && s.title.contains(" - ")) || s.album=="ytmusic" || s.artist.lowercased().hasSuffix(" - topic") || markers.contains{padded.contains(" "+$0+" ")})
        var a = s.artist.replacingOccurrences(of:" - Topic",with:"").replacingOccurrences(of:"YouTube · Chrome",with:"")
        var t = s.title.replacingOccurrences(of:#"(?i)\b(official music video|official lyric video|official audio|official video|official mv|music video|lyric video|lyrics?|visualizer|mv|official|4k|hd)\b"#,with:"",options:.regularExpression).replacingOccurrences(of:#"\(\s*\)|\[\s*\]"#,with:"",options:.regularExpression)
        if yt {
            t = t.replacingOccurrences(of:#"(?i)\s*[(\[]\s*(?:prod\.?\s*(?:by\b)?|produced by\b)\s+[^)\]]+[)\]]"#,with:"",options:.regularExpression)
            t = t.replacingOccurrences(of:#"(?i)\s*[(\[]\s*(ft\.?|feat\.?|featuring)\s+[^)\]]+[)\]]"#,with:"",options:.regularExpression)
            t = t.replacingOccurrences(of:#"(?i)\s*\[[^\]]*\b(?:ep|album|single)\s*\]\s*$"#,with:"",options:.regularExpression)
        }
        if yt {
            t=t.replacingOccurrences(of:#"(?i)\s*[(\[][^)\]]*\b(?:ost|original soundtrack)\b[^)\]]*[)\]]"#,with:"",options:.regularExpression)
        }
        let trim = CharacterSet(charactersIn:" |–—-•")
        if yt {
            t = t.replacingOccurrences(of:#"(?i)\s*[(\[]\s*(?:special performance|performance video|official performance|official visualizer)\s*/?\s*[)\]]"#,with:"",options:.regularExpression)
        }
        if yt {
            let fields = t.replacingOccurrences(of:" – ",with:" - ").replacingOccurrences(of:" — ",with:" - ").components(separatedBy:" | ").first!.components(separatedBy:" - ").map{$0.trimmingCharacters(in:trim)}.filter{!$0.isEmpty}
            if fields.count == 2 {
                let right = Self.norm(fields[1]), channel = Self.norm(a)
                let collaborators = fields[1].range(of:#"(?i)\s+(?:x|ft\.?|feat\.?|featuring|&)\s+"#,options:.regularExpression) != nil
                if collaborators && !channel.isEmpty && (" "+right+" ").contains(" "+channel+" ") {
                    t=fields[0];a=fields[1]
                } else if (!channel.isEmpty && (channel.contains(right) || right.contains(channel))) || (channel.isEmpty && fields[0].split(separator:" ").count >= 3 && fields[1].split(separator:" ").count==1 && credits==nil) {t = fields[0]; a = fields[1]}
                else if Self.versions(fields[1]).isEmpty {t = fields[1]; a = fields[0]}
            } else if fields.count == 1 {t = fields[0]}
        }
        track = t.trimmingCharacters(in:trim)
        artist = a.trimmingCharacters(in:trim)
    }
    func score(_ row:[String:Any],_ s:Song)->Double {
        guard let name = row["trackName"] as? String, let performer = row["artistName"] as? String else{return -1}
        if s.url.contains("/NBT53a-UQGA/") {
            return Self.norm(name)=="ban than em" && Self.norm(performer)=="huu stream" && abs((row["duration"] as? Double ?? 0)-s.duration)<2 && row["plainLyrics"] is String ? 80 : -1
        }
        if s.playahMV {
            guard let id = row["id"] as? Int, [3852026,10710176,3852025,38564810].contains(id),row["syncedLyrics"] is String else{return -1}
            return id==3852026 ? 120 : 110
        }
        let n = Self.norm(name), a = Self.norm(performer), x = Self.norm(track), y = Self.norm(artist)
        guard !x.isEmpty,!n.isEmpty,!a.isEmpty,Self.versions(name)==Self.versions(s.title) else{return -1}
        func similar(_ a:String,_ b:String)->Bool {a==b || (min(a.count,b.count)>2 && (" "+a+" ").contains(" "+b+" "))}
        let normal = similar(n,x) || similar(x,n)
        let reversed = n==y && a==x
        let credits = Set(y.split(separator:" ")).subtracting(["x","feat","ft","featuring","official","and"])
        let published = Set(a.split(separator:" ")).subtracting(["x","feat","ft","featuring","official","and"])
        let sameCredits = !credits.isEmpty && credits==published
        guard reversed || (normal && (y.isEmpty || sameCredits || similar(a,y) || similar(y,a))) else{return -1}
        let delta = abs((row["duration"] as? Double ?? 0)-s.duration)
        if s.duration>0 && delta>max(8,s.duration*0.05) {return -1}
        guard row["plainLyrics"] is String || row["syncedLyrics"] is String else{return -1}
        let extras = Set(a.split(separator:" ")).subtracting(y.split(separator:" ")).subtracting(["ft","feat","featuring"])
        let words = Set(Self.norm(s.title).split(separator:" "))
        let creditBonus = !extras.isEmpty && extras.isSubset(of:words) ? 18.0 : 0
        let base:Double = n==x || reversed ? 60 : 35
        let bonus:Double = row["syncedLyrics"] is String ? (delta<1 ? 14 : 6) : 0
        return base + (a==y ? 12.0 : creditBonus) + bonus - (s.duration>0 ? delta : 0)
    }
}
final class VolumeKeys {
    let sound:Volume
    init(_ sound:Volume){self.sound = sound}
    var tap:CFMachPort?
    var source:CFRunLoopSource?
    var showLight:(Float)->Void = {_ in}
    var held = Set<Int>()
    func stop(){
        if let source {CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes)}
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        held.removeAll()
    }
    var ready:Bool {
        guard let tap,CFMachPortIsValid(tap) else{return false}
        return CGEvent.tapIsEnabled(tap:tap)
    }
    func start(){
        if let tap {
            if CFMachPortIsValid(tap) {
                if !ready {CGEvent.tapEnable(tap:tap,enable:true)}
                if ready {return}
            }
            stop()
        }
        guard AXIsProcessTrusted() else{return}
        tap = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,eventsOfInterest:1 << NSEvent.EventType.systemDefined.rawValue,callback:{ _,type,event,ptr in
            guard let ptr else{return Unmanaged.passUnretained(event)}
            let owner = Unmanaged<VolumeKeys>.fromOpaque(ptr).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let port = owner.tap {CGEvent.tapEnable(tap:port,enable:true)}
            } else if type.rawValue == NSEvent.EventType.systemDefined.rawValue, let e = NSEvent(cgEvent:event), e.subtype.rawValue == 8 {
                let key = (e.data1 >> 16) & 65535, state = (e.data1 >> 8) & 255
                if [0,1,2,3,7].contains(key) {
                    if state == 11 && owner.held.remove(key) != nil {return nil}
                    if state == 10 && (!e.modifierFlags.contains(.option) || e.modifierFlags.contains(.shift)) {
                        if key == 7 && owner.held.contains(key) {return nil}
                        if owner.adjust(key,e.modifierFlags.contains([.shift,.option]) ? 1/64 : 1/16) {
                            owner.held.insert(key)
                            return nil
                        }
                    }
                }
            }
            return Unmanaged.passUnretained(event)
        },userInfo:Unmanaged.passUnretained(self).toOpaque())
        if let tap {
            source = CFMachPortCreateRunLoopSource(nil,tap,0)
            CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes)
            CGEvent.tapEnable(tap:tap,enable:true)
        }
    }
    func adjust(_ key:Int,_ step:Float)->Bool {
        if key == 2 || key == 3 {
            guard let (id,v) = Backlight.current() else{return false}
            let n = max(0,min(1,v+(key==2 ? step : -step)))
            guard Backlight.set?(id,n)==0 else{return false}
            DispatchQueue.main.async {self.showLight(n)}
            return true
        }
        let d = sound.device
        var v:Float = 0, m:UInt32 = 0, size:UInt32 = 4
        guard d != 0,AudioObjectGetPropertyData(d,&sound.volume,0,nil,&size,&v)==0 else{return false}
        let hasMute = AudioObjectGetPropertyData(d,&sound.mute,0,nil,&size,&m)==0
        if key == 7 {
            m = 1-m
            guard hasMute,AudioObjectSetPropertyData(d,&sound.mute,0,nil,4,&m)==0 else{return false}
        } else {
            v = min(1,max(0,v+(key == 0 ? step : -step)))
            guard AudioObjectSetPropertyData(d,&sound.volume,0,nil,4,&v)==0 else{return false}
            if m == 1 && v > 0 {
                m = 0
                AudioObjectSetPropertyData(d,&sound.mute,0,nil,4,&m)
            }
        }
        DispatchQueue.main.async {self.sound.read()}
        return true
    }
}
// Explicit opt-in. Observe newly created Notification Center banners only.
final class PhoneBridge {
    var observer:AXObserver?
    weak var view:Island?
    var banner:AXUIElement?
    var expiry:DispatchWorkItem?
    func stop(){
        if let observer {CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes)}
        observer = nil
        clear()
    }
    func clear(){
        expiry?.cancel()
        banner = nil
        view?.showPhone(false)
    }
    func start(_ island:Island)->Bool {
        stop()
        view = island
        guard AXIsProcessTrusted(),let proc = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.notificationcenterui").first else{return false}
        let pid = proc.processIdentifier
        guard AXObserverCreate(pid,{ _,element,_,ref in
            guard let ref else{return}
            let bridge = Unmanaged<PhoneBridge>.fromOpaque(ref).takeUnretainedValue()
            DispatchQueue.main.asyncAfter(deadline:.now()+0.16){bridge.receive(element)}
        },&observer) == .success,let observer else{return false}
        let app = AXUIElementCreateApplication(pid)
        let ok = AXObserverAddNotification(observer,app,kAXWindowCreatedNotification as CFString,Unmanaged.passUnretained(self).toOpaque())
        guard ok == .success else {stop();return false}
        CFRunLoopAddSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes)
        return true
    }
    func attr(_ el:AXUIElement,_ key:String)->AnyObject? {
        var v:CFTypeRef?
        guard AXUIElementCopyAttributeValue(el,key as CFString,&v) == .success else{return nil}
        return v
    }
    func nodes(_ root:AXUIElement)->[AXUIElement] {
        var result = [root],i = 0
        while i < result.count && result.count < 42 {
            let kids = attr(result[i],"AXChildren") as? [AXUIElement] ?? []
            result.append(contentsOf:kids.prefix(42-result.count))
            i += 1
        }
        return result
    }
    func isPhone(_ element:AXUIElement)->Bool {
        let role = attr(element,"AXRole") as? String
        guard role == "AXImage" || role == "AXButton" else{return false}
        return ["AXIdentifier","AXDescription","AXHelp"].contains {
            let s = (attr(element,$0) as? String ?? "").lowercased()
            return s.contains("iphone") && !s.contains("mirroring")
        }
    }
    func receive(_ window:AXUIElement){
        guard observer != nil, let view,!view.gaming,view.deadline==nil, !view.expanded, NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.loginwindow" else{return}
        AXUIElementSetMessagingTimeout(window,0.08)
        guard let val = attr(window,"AXSize"),CFGetTypeID(val)==AXValueGetTypeID() else{return}
        var size = CGSize.zero
        guard AXValueGetValue(val as! AXValue,.cgSize,&size),size.width<570,size.height<260,
              nodes(window).contains(where:isPhone) else{return}
        expiry?.cancel()
        banner = window
        view.showPhone(true)
        let task = DispatchWorkItem { [weak self] in self?.clear() }
        expiry = task
        DispatchQueue.main.asyncAfter(deadline:.now()+6,execute:task)
    }
    func preview()->[String] {
        guard let banner,view?.expanded == true, view?.deadline == nil else{return []}
        let items = nodes(banner)
        guard items.contains(where:isPhone) else{return []}
        return items.compactMap { item -> String? in
            guard attr(item,"AXRole") as? String == "AXStaticText",
                  let s = attr(item,"AXValue") as? String,!s.isEmpty else{return nil}
            return String(s.prefix(100))
        }.prefix(3).map{$0}
    }
}
final class Island:NSView {
    var segment=Loop(),loopTimer:Timer?
    var wordTiming=[Double:[WordStamp]](),wordIndex:Int?
    let studyLine=CALayer(),peek=CATextLayer()
    var shelf:NSPanel?,toast:NSPanel?,links=[URL](),dragActive=false
    var gaming=false, economy=false, night=false
    let motion=Motion8()
    var sceneStyle:Int {styleIndex}

    let phone = PhoneBridge()
    let phoneIcon = CALayer()
    var previewText:[String] = []
    var miniRight = UserDefaults.standard.bool(forKey:"MayMiniRight")
    var miniWidth = min(2,max(0,UserDefaults.standard.object(forKey:"MayMiniWidth") as? Int ?? 1))
    var miniEnabled = !UserDefaults.standard.bool(forKey:"HideSideLyric")
    var sideTimer:Timer?
    var sideText = ""
    var sidePanel:NSPanel?
    let sideLabel = CATextLayer(),sideNote = CATextLayer()
    let sideClip = CALayer(),sideWindowLayer=CALayer()
    let sideGlass=CAGradientLayer(),sideFeather=CAGradientLayer()
    let sideRing=CAShapeLayer(),sideTrack=CAShapeLayer()
    var sideIndex = -1
    var sideRate = 0.0, sideEpoch = 0.0, sideSpan = 0.0
    var sideSleeping = false
    func hideSide(){
        sideLabel.removeAnimation(forKey:"m8.opacity")
        sideTimer?.invalidate()
        sideTimer = nil
        sideClip.removeAnimation(forKey:"scroll")
        sideRing.removeAnimation(forKey:"phrase")
        sideIndex = -1
        if sidePanel?.isVisible == true {sidePanel?.orderOut(nil)}
        sideText = ""
    }
    func sideWindow()->NSPanel {
        if let p = sidePanel {return p}
        let p = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        let root = FlippedRoot()
        root.wantsLayer = true
        p.contentView = root
        let layer = root.layer!
        layer.masksToBounds = true
        layer.borderWidth = 0.7
        layer.cornerCurve = .continuous
        sideGlass.startPoint=CGPoint(x:0,y:0)
        sideGlass.endPoint=CGPoint(x:1,y:0.85)
        layer.addSublayer(sideGlass)
        layer.addSublayer(sideTrack)
        layer.addSublayer(sideRing)
        sideFeather.startPoint=CGPoint(x:0,y:0.5)
        sideFeather.endPoint=CGPoint(x:1,y:0.5)
        sideFeather.colors=[NSColor.clear.cgColor,NSColor.white.cgColor,NSColor.white.cgColor,NSColor.clear.cgColor]
        text(layer,sideNote,5,4,20,14,mint,"♪",true)
        layer.addSublayer(sideWindowLayer)
        sideWindowLayer.addSublayer(sideClip)
        sideClip.masksToBounds = true
        text(sideClip,sideLabel,0,0,200,12,.white)
        sideLabel.isWrapped = false
        sideLabel.truncationMode = .none
        sidePanel = p
        return p
    }
    func sideLyric(){
        sideTimer?.invalidate()
        sideTimer = nil
        guard !gaming,miniEnabled,!expanded,!hudVisible,!sideSleeping,phoneIcon.opacity==0,
            lyricsOn,song.playing,song.duration>0,!lines.isEmpty,!ignored,
            let main = window,let screen = main.screen else {hideSide();return}
        let now = song.time+offset-displayShift
        let i = lines.lastIndex{$0.0 <= now+0.025} ?? -1
        let rest=knownRest(at:song.time)
        let raw = i>=0 && song.time<song.duration ? lines[i].1.trimmingCharacters(in:.whitespacesAndNewlines) : ""
        let between = waitingForVoice || rest != nil || (raw.isEmpty && i+1<lines.count)
        let until = rest.map{$0.1-song.time} ?? (!waitingForVoice && i+1<lines.count ? lines[i+1].0-now:0)
        let seconds = Int(ceil(max(0,until)/max(song.rate,0.01)))
        let showClock = between && (rest != nil || !approximate) && seconds>0 && seconds<=5
        let value = between ? (showClock ? "•  •  •   "+String(seconds):"•  •  •") : raw
        let rate = max(0.01,song.rate)
        let elapsed = i<0 ? 0 : max(0,(now-lines[i].0)/rate)
        let remaining = i+1<lines.count ? min(lines[i+1].0-now,song.duration-song.time) : song.duration-song.time
        let span = max(0,elapsed+remaining/rate)
        let epoch = CACurrentMediaTime()-elapsed
        let changed = value != sideText || sideIndex != i || sidePanel?.isVisible != true
        if value.isEmpty {hideSide()}
        else if changed || sideRate != song.rate || abs(epoch-sideEpoch)>0.22 || abs(sideSpan-span)>0.22 {
            sideIndex = i
            sideRate = song.rate
            sideEpoch = epoch
            sideSpan = span
            let panel = sideWindow()
            let font = NSFont.systemFont(ofSize:12.5,weight:.semibold)
            let edge = main.frame.midX+80+(miniRight ? width/2 : -width/2)
            let room = miniRight ? screen.frame.maxX-edge : edge-screen.frame.minX
            let limit = min([CGFloat(158),220,292][miniWidth],room-48)
            guard limit>100 else{hideSide();return}
            let size = (value as NSString).size(withAttributes:[.font:font])
            let w = min(limit,max(92,ceil(size.width)+44))
            let h:CGFloat = min(28,top)
            let x = miniRight ? edge+2 : edge-2-w
            let rect = NSRect(x:round(x),y:round(main.frame.maxY-(top+h)/2),width:w,height:h)
            let was = panel.isVisible
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            panel.setFrame(rect,display:true)
            let layer = panel.contentView!.layer!
            let colour = albumTint.usingColorSpace(.sRGB) ?? mint
            let accent = NSColor(hue:colour.hueComponent,saturation:max(0.29,min(0.54,colour.saturationComponent)),brightness:1,alpha:1)
            layer.cornerRadius = h/2
            layer.backgroundColor = NSColor(white:0.035,alpha:transparent ? max(0.61,glassUI.density) : 1).cgColor
            layer.borderColor = NSColor.white.withAlphaComponent(0.48).cgColor
            sideGlass.frame=layer.bounds
            sideGlass.colors=[accent.withAlphaComponent(0.21).cgColor,accent.withAlphaComponent(0.08).cgColor,NSColor.white.withAlphaComponent(0.025).cgColor]
            sideGlass.locations=[0,0.42,1]
            let center=CGPoint(x:16,y:h/2)
            let arc=CGMutablePath()
            arc.addArc(center:center,radius:9,startAngle:-CGFloat.pi/2,endAngle:CGFloat.pi*1.5,clockwise:false)
            for ring in [sideTrack,sideRing] {
                ring.frame=layer.bounds
                ring.path=arc
                ring.lineWidth=1.45
                ring.fillColor=nil
                ring.lineCap = .round
            }
            sideTrack.strokeColor=accent.withAlphaComponent(0.2).cgColor
            sideRing.strokeColor=accent.cgColor
            sideRing.removeAnimation(forKey:"phrase")
            let portion=min(1,elapsed/max(0.01,span))
            sideRing.strokeEnd=reduced ? portion : 1
            if !reduced && remaining>0.05 && song.rate>0 {
                let a=CABasicAnimation(keyPath:"strokeEnd")
                a.fromValue=portion
                a.toValue=1
                a.duration=remaining/rate
                a.timingFunction=CAMediaTimingFunction(name:.linear)
                a.preferredFrameRateRange=CAFrameRateRange(minimum:10,maximum:24,preferred:15)
                sideRing.add(a,forKey:"phrase")
            }
            sideNote.frame=CGRect(x:6,y:center.y-7,width:20,height:16)
            sideNote.font=NSFont.systemFont(ofSize:11,weight:.bold)
            sideNote.fontSize=11
            sideNote.contentsScale=screen.backingScaleFactor
            sideNote.string = approximate ? "≈" : "♪"
            sideNote.foregroundColor=accent.cgColor
            sideLabel.font = font
            sideLabel.fontSize = 12.5
            let viewport = w-38
            let pad:CGFloat=ceil(size.width)+2>viewport ? 8 : 0
            let labelWidth=max(viewport,ceil(size.width)+2+2*pad)
            let travel=labelWidth-viewport
            sideClip.removeAnimation(forKey:"scroll")
            sideClip.bounds=CGRect(x:0,y:0,width:viewport,height:h-9)
            sideWindowLayer.frame=CGRect(x:28,y:round((h-16)/2),width:viewport,height:h-9)
            sideClip.frame=sideWindowLayer.bounds
            sideLabel.frame=CGRect(x:pad,y:0,width:labelWidth-2*pad,height:h-9)
            if travel>0 {
                sideFeather.frame=CGRect(x:0,y:0,width:viewport,height:h-9)
                sideFeather.locations=[0,NSNumber(value:Double(pad/viewport)),NSNumber(value:Double(1-pad/viewport)),1]
                sideWindowLayer.mask=sideFeather
            } else {sideWindowLayer.mask=nil}
            // Render once. Core Animation moves only the viewport between lyric cues.
            if travel>0 && song.rate>0 && span>0 && !reduced {
                let hold = min(0.42,span*0.14)
                let run = min(span-2*hold,max(1.1,travel/39))
                sideClip.bounds.origin.x = travel
                if elapsed < hold+run {
                    let scroll = CABasicAnimation(keyPath:"bounds.origin.x")
                    scroll.fromValue = 0
                    scroll.toValue = travel
                    scroll.beginTime = sideClip.convertTime(epoch+hold,from:nil)
                    scroll.fillMode = .backwards
                    scroll.duration = run
                    scroll.timingFunction = CAMediaTimingFunction(controlPoints:0.18,0.04,0.82,0.96)
                    sideClip.add(scroll,forKey:"scroll")
                }
            }
            sideLabel.string = value
            sideLabel.contentsScale = screen.backingScaleFactor
            if changed && !reduced {
                let fade = CATransition()
                fade.type = .push
                fade.subtype = .fromBottom
                fade.duration = was ? 0.15 : 0.20
                sideLabel.add(fade,forKey:"line")
            }
            CATransaction.commit()
            if !was {panel.orderFrontRegardless()}
            sideText = value
        }
        var nextMark=Double.infinity
        if between {
            if !reduced && sideLabel.animation(forKey:"m8.opacity")==nil {motion.pulse(sideLabel,"opacity",[0.4,1,0.4],1.2,true)}
            if reduced {sideLabel.removeAnimation(forKey:"m8.opacity")}
        } else {
            sideLabel.removeAnimation(forKey:"m8.opacity")
            if i>=0,let marks=wordStamps(i),!marks.isEmpty,raw==lines[i].1 {
                let index=marks.lastIndex{$0.time<=now+0.018} ?? -1
                if index+1<marks.count {nextMark=marks[index+1].time-now}
                let text=NSMutableAttributedString(string:raw,attributes:[.font:NSFont.systemFont(ofSize:12.5,weight:.semibold),.foregroundColor:NSColor.white.withAlphaComponent(0.76)])
                if index>=0 {
                    let end=index+1<marks.count ? marks[index+1].start:text.length
                    if end>0 && end<=text.length {text.addAttribute(.foregroundColor,value:motion.opt.accent ? motion.highlight:mint,range:NSRange(location:0,length:end))}
                }
                CATransaction.begin();CATransaction.setDisableActions(true);sideLabel.string=text;CATransaction.commit()
            }
        }
        if song.rate>0 && song.time<song.duration {
            let boundary=voiceRanges.map{$0.0}.filter{$0>song.time}.min() ?? song.duration
            let interval=rest.map{$0.1-song.time} ?? min(remaining,boundary-song.time)
            let delay = between ? (until>0 ? max(0.05,min(1.0,until/song.rate)):1.0):max(0.04,min(nextMark,interval)/song.rate)
            let timer = Timer(timeInterval:max(0.015,delay-0.012),repeats:false){[weak self] _ in self?.sideLyric()}
            timer.tolerance = 0.008
            RunLoop.main.add(timer,forMode:.common)
            sideTimer = timer
        }
    }

    func showPhone(_ active:Bool){
        if active && phoneIcon.opacity==0 && !reduced && motion.opt.events {motion.pulse(phoneIcon,"transform.scale",[0.22,1.21,1],0.48)}
        phoneIcon.opacity = active ? 1 : 0
        sideLyric()
        compactSky()
        if window != nil && !expanded {reshape(false)}
        if !active {
            previewText = []
            if expanded {refresh()}
        }
    }

    override var isFlipped: Bool { true }
    let shell = CAShapeLayer(), body = CALayer()
    let mint = NSColor(srgbRed:0.46,green:0.95,blue:0.79,alpha:1)
    let clock = CATextLayer(), date = CATextLayer(), power = CATextLayer(), action = CATextLayer()
    var top: CGFloat = 32, gap: CGFloat = 190
    var expanded = false
    var quick=false, reading=false, held=false
    let glassUI=GlassUI()
    override func mouseMoved(with event:NSEvent){
        guard expanded,!reduced,transparent else{return}
        let p=convert(event.locationInWindow,from:nil)
        CATransaction.begin();CATransaction.setDisableActions(true)
        glassUI.halo.position=p
        body.setAffineTransform(CGAffineTransform(translationX:max(-2,min(2,(p.x-200)/90)),y:0))
        if motion.opt.pet && !cat.isHidden {cat.setAffineTransform(CGAffineTransform(rotationAngle:max(-0.1,min(0.1,(p.x-200)/1800))))}
        CATransaction.commit()
    }
    var pending: DispatchWorkItem?, tick: Timer?, alarm: Timer?
    var deadline: Date?
    let format = DateFormatter()
    let day = DateFormatter()
    let mini = CALayer(), tile = CALayer(), tint = CAGradientLayer(), progress = CAGradientLayer()
    var tiny:[CALayer] = []
    let wings = [CALayer(),CALayer()]
    var miniSky = !UserDefaults.standard.bool(forKey:"MayHideMiniStars")
    var starsEnabled:Bool {[0,1,6,8,9].contains(sceneStyle) && miniSky}
    var occupied:Bool {!song.title.isEmpty || phoneIcon.opacity>0}
    var wingWidth:CGFloat {starsEnabled ? min(occupied ? 61 : 33,194-gap/2) : (occupied ? 39 : 0)}
    var width:CGFloat {gap+2*wingWidth}
    var skyState = ""
    func compactSky(){
        let active = starsEnabled && !expanded
        let speed = (reduced || ProcessInfo.processInfo.isLowPowerModeEnabled) ? 0 : speedIndex
        let key = active ? "\(sceneStyle)-\(speed)-\(occupied)-\(gap)-\(top)" : "off"
        guard skyState != key else{return}
        skyState = key
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        let room = wingWidth - (occupied ? 34 : 1) - 4
        for (i,wing) in wings.enumerated(){
            wing.sublayers = nil
            wing.isHidden = !active || room<8 || (hudVisible && i==0)
            guard active,room>=8 else{continue}
            let x = i==0 ? small.minX+4 : small.maxX-4-room
            wing.frame = CGRect(x:x,y:3,width:room,height:top-7)
            wing.masksToBounds = true
            wing.cornerRadius = 5
            if sceneStyle != 1 {motion.wing(self,wing,i,speed>0);continue}
            let h = wing.bounds.height
            let ice = NSColor(srgbRed:0.63,green:0.83,blue:1,alpha:1)
            let violet = NSColor(srgbRed:0.72,green:0.65,blue:1,alpha:1)
            let color = i==0 ? ice : violet
            for j in 0..<5 {
                let dot = CALayer()
                let d:CGFloat = j==0 ? 1.7 : 1.05
                let u = [0.24,0.67,0.15,0.85,0.48][j]
                let v = [0.24,0.13,0.67,0.75,0.88][j]
                box(wing,dot,(room-d)*(i==0 ? u : 1-u),(h-d)*v,d,d,color.withAlphaComponent(j==0 ? 0.84 : 0.52),d/2)
            }
            let trail = CAGradientLayer()
            trail.bounds = CGRect(x:0,y:0,width:15,height:1.2)
            trail.position = CGPoint(x:room*0.55,y:h*0.49)
            trail.startPoint = CGPoint(x:0,y:0.5)
            trail.endPoint = CGPoint(x:1,y:0.5)
            trail.colors = [NSColor.white.cgColor,color.withAlphaComponent(0.75).cgColor,color.withAlphaComponent(0).cgColor]
            trail.locations = [0,0.19,1]
            trail.transform = CATransform3DMakeRotation(-0.53,0,0,1)
            trail.cornerRadius = 0.6
            trail.opacity = 0.58
            wing.addSublayer(trail)
            box(trail,CALayer(),-0.35,-0.4,2,2,.white,1)
            guard speed>0 else{continue}
            let move = CAKeyframeAnimation(keyPath:"position")
            let p = CGPoint(x:room+7,y:2)
            let q = CGPoint(x:-7,y:h-2)
            move.values = [p,q,q]
            move.keyTimes = [0,0.43,1]
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            fade.values = [0,0.95,0.82,0,0]
            fade.keyTimes = [0,0.12,0.24,0.43,1]
            let group = CAAnimationGroup()
            group.duration = speed==1 ? 6.2 : speed==3 ? 3.2 : 4.7
            move.duration = group.duration
            fade.duration = group.duration
            group.animations = [move,fade]
            group.timeOffset = i==0 ? 0.28 : group.duration*0.54
            group.repeatCount = .infinity
            group.preferredFrameRateRange = CAFrameRateRange(minimum:12,maximum:24,preferred:20)
            trail.add(group,forKey:"shoot")
        }
    }

    var chrome = UserDefaults.standard.string(forKey:"source") != "Spotify"
    var listen:Timer?
    var available = true
    var badge = CATextLayer()
    func decorate(){
        box(layer!,mini,0,0,400,top)
        mini.sublayers = nil
        skyState = ""
        for wing in wings {layer?.insertSublayer(wing,below:mini)}
        box(layer!,phoneIcon,200-gap/2-31,(top-24)/2,24,24,.black,5)
        icon(phoneIcon,"iphone")

        phoneIcon.opacity = 0
        let side = min(24,top-8)
        box(mini,tile,200-gap/2-7-side,(top-side)/2-0.5,side,side,NSColor(white:0.15,alpha:1),6)
        tile.masksToBounds = true
        tile.cornerCurve = .continuous
        tile.borderWidth=0.65
        tile.borderColor=NSColor.white.withAlphaComponent(0.23).cgColor
        tile.contentsGravity = .resizeAspectFill
        tiny = []
        for i in 0..<5 {
            let l = CALayer()
            box(mini,l,200+gap/2+8+CGFloat(i)*4.6,(top-15)/2,2.8,14,mint,1.4)
            tiny.append(l)
        }
        tint.frame = CGRect(x:19,y:0,width:362,height:96)
        tint.cornerRadius = 22
        tint.startPoint = CGPoint(x:0,y:0)
        tint.endPoint = CGPoint(x:0.96,y:0.64)
        tint.isHidden = true
        progress.frame = CGRect(x:0,y:0,width:330,height:3)
        progress.startPoint = CGPoint(x:0,y:0.5)
        progress.endPoint = CGPoint(x:1,y:0.5)
        fill.masksToBounds = true
        fill.addSublayer(progress)
        text(body,badge,245,58,36,10,mint,"",true)
        palette()
    }
    func palette(image:CGImage? = nil) {
        var color = mint
        if let image {
            var rgba = [UInt8](repeating:0,count:4)
            rgba.withUnsafeMutableBytes { buf in
                if let c = CGContext(data:buf.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue){
                    c.interpolationQuality = .high
                    c.draw(image,in:CGRect(x:0,y:0,width:1,height:1))
                }
            }
            let c = NSColor(srgbRed:CGFloat(rgba[0])/255,green:CGFloat(rgba[1])/255,blue:CGFloat(rgba[2])/255,alpha:1)
            if c.saturationComponent > 0.09 {color = NSColor(hue:c.hueComponent,saturation:0.39,brightness:1,alpha:1)}
        }
        let end = NSColor(hue:(color.hueComponent+0.105).truncatingRemainder(dividingBy:1),saturation:0.32,brightness:1,alpha:1)
        for list in [tiny,bars] {
            for (i,b) in list.enumerated(){b.backgroundColor = color.blended(withFraction:CGFloat(i)/CGFloat(list.count),of:end)?.cgColor}
        }
        if controls.count==3 {
            controls[1].accent = color
            controls[1].paint()
        }
        if #available(macOS 26.0,*),let g = transport as? NSGlassEffectView {
            g.tintColor = color.withAlphaComponent(0.10)
        }
        albumTint = color
        if sidePanel?.isVisible==true {sideText="";sideLyric()}
        verseColors(color)
        if expanded && [0,1,3,6,8,9].contains(styleIndex) {
            startScene(true)
            if image != nil && !reduced {motion.pulse(surface,"opacity",[0.45,1],0.5)}
        }
        progress.colors = [color.cgColor,end.cgColor]
        tint.colors = [color.withAlphaComponent(0.19).cgColor,color.withAlphaComponent(0).cgColor]
        [power,action,badge].forEach{$0.foregroundColor = color.cgColor}
        focusPill.backgroundColor = color.withAlphaComponent(0.14).cgColor
        level.backgroundColor = color.cgColor
    }
    let focusPill = CALayer()
    func copyArt(){
        tile.contentsGravity = cover.contentsGravity
        tile.contents = cover.contents
        tile.add(CATransition(),forKey:"swap")
    }
    func monitor(){
        listen?.invalidate()
        guard connected,!testing else{return}
        sync()
        listen = Timer.scheduledTimer(withTimeInterval:3.5,repeats:true){[weak self] _ in
            guard let self,!self.expanded,self.ccTimer==nil,self.voiceTask==nil else{return}
            self.sync()
        }
        listen?.tolerance = 0.55
    }
    func choose(_ yt:Bool){
        chrome = yt
        UserDefaults.standard.set(yt ? "YouTube" : "Spotify",forKey:"source")
        connected = true
        UserDefaults.standard.set(true,forKey:yt ? "youtube" : "spotify")
        accept(Song())
        updateSong()
        monitor()
    }
    var tabID = 0
    var small: NSRect { NSRect(x:(400-width)/2,y:0,width:width,height:top) }
    let verse = CAGradientLayer(), paper = CALayer(), footer = CALayer()
    let verseLabel = CATextLayer(), verseTime = CATextLayer()
    var rows:[Int:CATextLayer] = [:]
    var verseOpen = false
    var verseIndex:Int?
    var browseIndex:Int?
    var resumeAt = Date.distantPast
    var tall:CGFloat {verseOpen ? 174 : 0}
    var activeRect:NSRect {CGRect(x:0,y:0,width:400,height:top+height)}
    func verseColors(_ color:NSColor) {
        let h = color.usingColorSpace(.sRGB)?.hueComponent ?? 0.49
        verse.colors = [NSColor(hue:h,saturation:0.62,brightness:0.46,alpha:0.98).cgColor,
                        NSColor(hue:h,saturation:0.68,brightness:0.26,alpha:0.99).cgColor]
        verse.startPoint = CGPoint(x:0.1,y:0)
        verse.endPoint = CGPoint(x:0.9,y:1)
    }
    func installVerse(){
        verse.sublayers = nil
        paper.sublayers = nil
        rows.removeAll()
        verseOpen = false
        verseIndex = nil
        box(body,verse,26,104,348,218,.clear,19)
        verse.masksToBounds = true
        verse.isHidden = true
        verseColors(albumTint)
        text(verse,verseLabel,16,12,220,12,.white,"Lời bài hát")
        text(verse,verseTime,238,12,94,12,.white,"",false)
        verseTime.alignmentMode = .right
        box(verse,paper,16,33,316,181)
        paper.masksToBounds = true
        let edge = CAGradientLayer()
        edge.frame = paper.bounds
        edge.colors = [NSColor.clear.cgColor,NSColor.black.cgColor,NSColor.black.cgColor,NSColor.clear.cgColor]
        edge.locations = [0,0.10,0.87,1]
        paper.mask = edge
        footer.sublayers = nil
        box(body,footer,0,0,400,222)
    }
    func resetVerse(){
        browseIndex = nil
        verseIndex = nil
        rows.removeAll()
        paper.sublayers = nil
    }
    func showVerse(_ on:Bool){
        guard on != verseOpen else{return}
        verseOpen = on
        resetVerse()
        verse.isHidden = !on
        lyric.isHidden = on
        footer.setAffineTransform(CGAffineTransform(translationX:0,y:tall))
        if expanded {
            reshape(true)
            if on && !reduced {
                let a = CABasicAnimation(keyPath:"opacity")
                a.fromValue = 0;a.toValue = 1;a.duration = 0.32
                verse.add(a,forKey:"show")
            }
        }
    }
    var verseCount:Int {lines.isEmpty ? plain.count : lines.count}
    func verseText(_ index:Int)->String {
        if index<0 {return "♪   ♪   ♪"}
        let s = lines.isEmpty ? plain[index] : lines[index].1
        return s.isEmpty ? "♪   ♪   ♪" : s
    }
    var firstVocal:Double? {
        guard let first = lines.first(where:{!$0.1.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}) else{return nil}
        return max(0,first.0+learned-offset)
    }
    func drawVerse(_ t:Double){
        let recorded=knownRest(at:t)
        let live = gapNext ?? recorded?.2 ?? (firstPending ? -1 : lines.isEmpty ? page : (lines.lastIndex{$0.0 <= t+offset-displayShift+0.025} ?? -1))
        if Date()>=resumeAt {browseIndex=nil}
        let index = min(verseCount-1,browseIndex ?? live)
        let clockText = song.duration>0 ? Song.stamp(min(t,song.duration))+" / "+Song.stamp(song.duration) : "Cuộn tay"
        if verseTime.string as? String != clockText {verseTime.string = clockText}
        let suffix = approximate ? "  ·  Ước tính" : ""
        var label = "Lời bài hát"+suffix
        if let first = firstVocal,t<first {label = "Dạo đầu  ·  "+Song.stamp(ceil((first-t)/max(0.01,song.rate)))+suffix}
        if firstPending {label="Đang dò giọng hát…"}
        if recorded != nil || gapAt != nil || (lines.indices.contains(live) && lines[live].1.isEmpty) {label="Nhạc dạo"}
        if browseIndex != nil {label = "Bấm câu để phát"}
        if verseLabel.string as? String != label {verseLabel.string = label}
        if verseIndex != index || browseIndex != nil {wordIndex=nil}
        defer {if browseIndex==nil && gapAt==nil {paintWord(index,t+offset-displayShift)}}
        guard verseIndex != index else{return}
        let previous = verseIndex
        verseIndex = index
        let range = max(index == -1 ? -1 : 0,index-3)...min(index+5,verseCount-1)
        let font = NSFont.systemFont(ofSize:19,weight:.bold)
        var sizes:[Int:CGFloat] = [:]
        var texts:[Int:NSAttributedString] = [:]
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 1
        for i in range {
            let value = NSAttributedString(string:verseText(i),attributes:[.font:font,.foregroundColor:NSColor.white,.paragraphStyle:paragraph])
            let rect = value.boundingRect(with:CGSize(width:314,height:1000),options:[.usesLineFragmentOrigin,.usesFontLeading])
            sizes[i] = min(123,ceil(rect.height)+3)
            texts[i] = value
        }
        let currentH = sizes[index] ?? 26
        var y = min(65,max(5,80-currentH/2))
        if index<=0 {y=14}
        else if index==1 {y=min(y,(sizes[0] ?? 26)+22)}
        for i in range where i<index {y -= (sizes[i] ?? 26)+10}
        for i in Array(rows.keys) where !range.contains(i) {rows.removeValue(forKey:i)?.removeFromSuperlayer()}
        let motion = !reduced && previous != nil && abs((previous ?? 0)-index)<=3
        for i in range {
            let existing = rows[i]
            let l = existing ?? CATextLayer()
            let before = l.presentation() ?? l
            let oldY = before.position.y, oldOpacity = before.opacity, oldScale = before.transform.m11
            if existing==nil {
                l.contentsScale = 2
                l.isWrapped = true
                l.alignmentMode = .left
                l.anchorPoint = CGPoint(x:0,y:0.5)
                l.string = texts[i]
                paper.addSublayer(l)
                rows[i] = l
            }
            let h = sizes[i] ?? 26
            l.string=texts[i]
            l.bounds = CGRect(x:0,y:0,width:316,height:h)
            l.position = CGPoint(x:0,y:y+h/2)
            let scale:CGFloat = i==index ? 1 : 0.935
            l.transform = CATransform3DMakeScale(scale,scale,1)
            l.opacity = (gapAt != nil || recorded != nil) && browseIndex==nil ? 0.42 : i==index ? 1 : i<index ? 0.49 : 0.63
            if motion {
                let move = CABasicAnimation(keyPath:"position.y")
                move.fromValue = existing == nil ? l.position.y + ((previous ?? 0)<index ? 36 : -36) : oldY
                move.toValue = l.position.y
                let fade = CABasicAnimation(keyPath:"opacity")
                fade.fromValue = existing == nil ? 0 : oldOpacity
                fade.toValue = l.opacity
                let zoom = CABasicAnimation(keyPath:"transform.scale")
                zoom.fromValue = oldScale
                zoom.toValue = scale
                let group = CAAnimationGroup()
                group.duration = browseIndex == nil ? 0.38 : 0.22
                group.animations = [move,fade,zoom]
                group.timingFunction = CAMediaTimingFunction(controlPoints:0.20,0.81,0.23,1)
                l.add(group,forKey:"scroll")
            }
            y += h+10
        }
    }
    func pickVerse(_ point:CGPoint){
        let y = point.y-top-137
        guard y>=0,y<=181,point.x>=26,point.x<=374 else{return}
        guard let item = rows.first(where:{ let frame = ($0.value.presentation() ?? $0.value).frame;return y>=frame.minY-4 && y<=frame.maxY+4 }) else{return}
        let i = item.key
        guard i>=0 else{return}
        if lines.isEmpty {page=i;return}
        guard lines.indices.contains(i),song.duration>0,(!chrome || available) else{return}
        let pos = min(song.duration-0.1,max(0,lines[i].0-offset+displayShift+0.04))
        browseIndex = nil
        if testing {song.position = pos;return}
        pinnedTab=tabID;pinUntil=Date().addingTimeInterval(8)
        sync(chrome ? "seek:"+String(pos) : "set player position to "+String(pos))
    }

    var full: NSRect { NSRect(x:0,y:0,width:400,height:top+396) }
    let backdrop = FlippedRoot()
    let surface = CALayer(), cutout = CAShapeLayer(), glassClip = CAShapeLayer(), rim = CAShapeLayer()
    var material:NSView?
    var albumTint = NSColor.systemTeal
    var styleIndex = min(9,max(0,UserDefaults.standard.object(forKey:"MayBackground7") as? Int ?? 6))
    var speedIndex = UserDefaults.standard.object(forKey:"MayMotion") as? Int ?? 2
    var opacityIndex = UserDefaults.standard.object(forKey:"MayGlass7") as? Int ?? 0
    var transparent:Bool { !gaming && !economy && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency && opacityIndex != 2 }
    func installBackdrop(){
        backdrop.removeFromSuperview()
        backdrop.frame = frame
        backdrop.wantsLayer = true
        backdrop.layer?.mask = glassClip
        superview?.addSubview(backdrop,positioned:.below,relativeTo:self)
        material?.removeFromSuperview()
        material=nil
        surface.frame = bounds
        surface.mask = cutout
        layer?.insertSublayer(surface,above:shell)
        rim.frame = bounds
        rim.lineWidth = 0.65
        rim.fillColor = nil
        layer?.insertSublayer(rim,above:surface)
        for mask in [cutout,glassClip,rim] {
            mask.frame = bounds
            mask.path = path(false)
        }
        backdrop.isHidden = true
        surface.opacity = 0
        rim.opacity = 0
        shell.fillColor = NSColor.black.cgColor
    }
    func loadGlass(){
        material?.removeFromSuperview()
        if #available(macOS 26.0,*) {
            let g = NSGlassEffectView(frame:CGRect(x:12,y:-26,width:376,height:full.height+26))
            g.style = .regular
            g.cornerRadius = glassUI.radius
            g.appearance = NSAppearance(named:.darkAqua)
            material = g
        } else {
            let g = NSVisualEffectView(frame:bounds)
            g.material = .hudWindow
            g.blendingMode = .behindWindow
            g.state = .active
            material = g
        }
        if let material {backdrop.addSubview(material)}
    }
    func startScene(_ visible:Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        let old = surface.presentation()?.opacity ?? surface.opacity
        surface.sublayers = nil
        if visible && transparent && material==nil {loadGlass()}
        backdrop.isHidden = !visible || !transparent
        surface.opacity = visible ? 1 : 0
        rim.opacity = surface.opacity
        let dark:CGFloat = transparent ? (opacityIndex==0 ? glassUI.density : 0.63) : 1
        shell.fillColor = NSColor(white:0.012,alpha:visible ? dark : 1).cgColor
        guard visible else{return}
        if !reduced && old < 1 {
            let fade = CABasicAnimation(keyPath:"opacity")
            fade.fromValue = old
            fade.toValue = 1
            fade.duration = 0.3
            surface.add(fade,forKey:"reveal")
        }
        let speed:Double = reduced || speedIndex==0 ? 0 : speedIndex==1 ? 0.52 : speedIndex==3 ? 1.65 : 1
        let a:NSColor,b:NSColor
        switch sceneStyle {
        case 6: a = .systemTeal;b = .systemBlue
        case 7: a = .systemPink;b = .systemPurple
        case 1: a = .systemIndigo; b = NSColor(srgbRed:0.43,green:0.7,blue:1,alpha:1)
        case 2: a = .systemCyan; b = .systemBlue
        case 3: a = albumTint; b = NSColor(hue:(albumTint.hueComponent+0.12).truncatingRemainder(dividingBy:1),saturation:0.65,brightness:1,alpha:1)
        case 4: a = .lightGray; b = .white
        case 5: a = NSColor(srgbRed:1,green:0.43,blue:0.21,alpha:1);b = .systemPink
        default: a = NSColor(srgbRed:0.04,green:0.96,blue:0.81,alpha:1); b = NSColor(srgbRed:0.59,green:0.36,blue:1,alpha:1)
        }
        if #available(macOS 26.0,*),let g = material as? NSGlassEffectView {
            g.style = opacityIndex==0 ? .clear : .regular
            g.tintColor = sceneStyle==4 ? nil : b.withAlphaComponent(0.07)
        }
        rim.strokeColor = NSColor.white.withAlphaComponent(0.58).cgColor
        func loop(_ l:CALayer,_ key:String,_ from:Any,_ to:Any,_ seconds:Double,_ phase:Double=0,repeatBack:Bool=true){
            guard speed>0 else{return}
            let m = CABasicAnimation(keyPath:key)
            m.fromValue=from;m.toValue=to
            m.duration=seconds/speed
            m.repeatCount = .infinity
            m.autoreverses = repeatBack
            m.timeOffset = phase*m.duration
            m.timingFunction = CAMediaTimingFunction(name:repeatBack ? .easeInEaseOut : .linear)
            m.preferredFrameRateRange = CAFrameRateRange(minimum:15,maximum:30,preferred:24)
            l.add(m,forKey:key)
        }
        func pool(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor,_ power:CGFloat,_ dx:CGFloat,_ dy:CGFloat,_ period:Double){
            let l = CAGradientLayer()
            l.type = .radial
            l.startPoint = CGPoint(x:0.5,y:0.5)
            l.endPoint = CGPoint(x:1,y:1)
            l.colors = [color.withAlphaComponent(power).cgColor,color.withAlphaComponent(power*0.48).cgColor,color.withAlphaComponent(0).cgColor]
            l.frame = CGRect(x:x-r,y:y-r,width:r*2,height:r*2)
            surface.addSublayer(l)
            loop(l,"position",CGPoint(x:x,y:y),CGPoint(x:x+dx,y:y+dy),period)
        }
        if sceneStyle>=6 {
            let sea=CAGradientLayer()
            sea.frame=bounds
            sea.colors=[NSColor.black.cgColor, a.withAlphaComponent(0.28).cgColor,b.withAlphaComponent(0.32).cgColor,NSColor.black.withAlphaComponent(0.38).cgColor]
            surface.addSublayer(sea)
        } else if sceneStyle != 4 {
            pool(20,top+25,167,a,0.53,92,-48,5.7)
            pool(370,top+155,181,b,0.55,-77,73,7.3)
            pool(128,top+258,154,a,0.32,86,-30,6.6)
        }
        if [0,3,5,6,7].contains(sceneStyle) {
            func wave(_ y:CGFloat,_ bend:CGFloat)->CGPath {
                let p = CGMutablePath()
                p.move(to:CGPoint(x:-5,y:y))
                p.addCurve(to:CGPoint(x:405,y:y-54),control1:CGPoint(x:131,y:y-bend),control2:CGPoint(x:270,y:y+bend-10))
                p.addCurve(to:CGPoint(x:-5,y:y+1),control1:CGPoint(x:234,y:y+bend+85),control2:CGPoint(x:126,y:y-bend-41))
                return p
            }
            for i in 0...1 {
                let w = CAShapeLayer()
                let y:CGFloat = i==0 ? top+164 : top+189
                w.path = wave(y,94)
                let c = i==0 ? a : b
                w.fillColor = c.withAlphaComponent(0.105).cgColor
                w.strokeColor = c.withAlphaComponent(0.23).cgColor
                w.lineWidth = 0.7
                surface.addSublayer(w)
                loop(w,"path",wave(y,94),wave(y+42,-26),5.8+Double(i),Double(i)*0.6)
            }
        }
        if sceneStyle==1 || sceneStyle==2 || sceneStyle==6 {
            let stars = sceneStyle != 2
            for i in 0..<(stars ? 14 : 8) {
                let x = CGFloat(16+(i*137+11)%365)
                let y = CGFloat(29+(i*79+17)%224)
                let r = stars ? 0.55+CGFloat(i%4)*0.26 : CGFloat(3+(i*7)%12)
                let dot = CAGradientLayer()
                dot.frame = CGRect(x:x-r,y:y-r,width:2*r,height:2*r)
                dot.cornerRadius = r
                dot.colors = stars ? [NSColor.white.cgColor,b.cgColor] : [NSColor.white.withAlphaComponent(0.47).cgColor,NSColor.white.withAlphaComponent(0.015).cgColor,a.withAlphaComponent(0.15).cgColor]
                dot.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
                dot.borderWidth = stars ? 0 : 0.55
                dot.opacity = stars ? 0.65 : 0.48
                surface.addSublayer(dot)
                let phase = Double(i*13%37)/37
                if stars {
                    loop(dot,"opacity",0.14,0.9,1.3+Double(i%4)*0.6,phase)
                } else {
                    loop(dot,"position.y",full.height+20,-16,9+Double(i%7),phase,repeatBack:false)
                    loop(dot,"position.x",x-7,x+8,2.4+Double(i%3),phase)
                }
            }
            if stars && speed>0 {
                let streak = CAGradientLayer()
                streak.frame = CGRect(x:440,y:25,width:60,height:1.3)
                streak.colors = [NSColor.white.withAlphaComponent(0.52).cgColor,b.withAlphaComponent(0).cgColor]
                streak.startPoint = CGPoint(x:0,y:0.5);streak.endPoint = CGPoint(x:1,y:0.5)
                streak.transform = CATransform3DMakeRotation(-0.38,0,0,1)
                surface.addSublayer(streak)
                let fly = CAKeyframeAnimation(keyPath:"position")
                fly.values = [CGPoint(x:440,y:35),CGPoint(x:-50,y:231),CGPoint(x:-50,y:231)]
                fly.keyTimes = [0,0.21,1]
                fly.duration = 6.4/speed
                fly.repeatCount = .infinity
                streak.add(fly,forKey:"shoot")
            }
        }
        motion.scene(self,speed)
        let shade = CAGradientLayer()
        shade.frame = bounds
        shade.colors = [NSColor.black.cgColor,NSColor.black.cgColor,NSColor.black.withAlphaComponent(0.06).cgColor,NSColor.black.withAlphaComponent(0.40).cgColor,NSColor.black.withAlphaComponent(0.09).cgColor]
        shade.locations = [0,NSNumber(value:Double(top-5)/full.height),0.25,0.61,1]
        surface.addSublayer(shade)
        let shine = CAGradientLayer()
        shine.frame = bounds
        shine.startPoint = CGPoint(x:0.08,y:0.14);shine.endPoint = CGPoint(x:0.91,y:0.89)
        shine.colors = [0.065,0.01,0.0,0.05].map{NSColor.white.withAlphaComponent($0).cgColor}
        surface.addSublayer(shine)
        if transparent && !reduced {surface.addSublayer(glassUI.halo)}
    }

    func setup(_ screen:NSScreen) {
        if motion.tab != 0 {motion.page(self,0)}
        hideSide()
        defer {sideLyric()}
        pending?.cancel()
        tick?.invalidate();tick=nil
        expanded = false; quick=false; reading=false;held=false
        top = max(26, screen.safeAreaInsets.top)
        if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            gap = min(310,max(130,r.minX-l.maxX))
        }
        window?.setFrame(NSRect(x:screen.frame.midX-360,y:screen.frame.maxY-full.height,width:560,height:full.height),display:true)
        frame = CGRect(x:160,y:0,width:400,height:full.height)
        wantsLayer = true
        layer?.addSublayer(shell)
        installBackdrop()
        layer?.addSublayer(body)
        shell.fillColor = NSColor.black.cgColor
        design()
        format.dateFormat = "HH:mm"
        day.locale = Locale(identifier:"vi_VN")
        day.dateFormat = "EEEE, d MMMM"
        shell.removeAllAnimations()
        body.removeAllAnimations()
        shell.path = path(false)
        body.opacity = 0
        updateTrackingAreas()
    }
    func path(_ open:Bool) -> CGPath {
        let p = CGMutablePath()

        let a:CGFloat = open ? 12 : small.minX+1
        let b = 400-a, h = open ? top+height : top-(song.title.isEmpty ? 1 : 0)
        let r:CGFloat = open ? glassUI.radius : 10, k:CGFloat = open ? 12 : 5
        p.move(to:CGPoint(x:a-k,y:0))
        p.addQuadCurve(to:CGPoint(x:a,y:k),control:CGPoint(x:a,y:0))
        p.addLine(to:CGPoint(x:a,y:h-r))
        p.addQuadCurve(to:CGPoint(x:a+r,y:h),control:CGPoint(x:a,y:h))
        p.addLine(to:CGPoint(x:b-r,y:h))
        p.addQuadCurve(to:CGPoint(x:b,y:h-r),control:CGPoint(x:b,y:h))
        p.addLine(to:CGPoint(x:b,y:k))
        p.addQuadCurve(to:CGPoint(x:b+k,y:0),control:CGPoint(x:b,y:0))
        p.closeSubpath()
        return p
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect:expanded ? activeRect : small,options:[.activeAlways,.mouseEnteredAndExited,.mouseMoved],owner:self,userInfo:nil))
    }
    func inside(_ rect:NSRect) -> Bool {
        guard let w = window else {return false}
        return rect.contains(convert(w.mouseLocationOutsideOfEventStream,from:nil))
    }
    override func mouseEntered(with event:NSEvent) { schedule(true) }
    override func mouseExited(with event:NSEvent) {body.setAffineTransform(.identity);cat.setAffineTransform(.identity);schedule(false)}
    func schedule(_ show:Bool) {
        guard !dragActive,!(gaming && show),!held else{return}
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.inside(self.expanded ? self.activeRect : self.small) == show else {return}
            if show && !self.expanded {self.quick=true};self.setOpen(show)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline:.now() + (show ? 0.10 : 0.18),execute:work)
    }
    func setOpen(_ show:Bool) {
        guard show != expanded else {return}
        expanded = show
        if !show {body.setAffineTransform(.identity);cat.setAffineTransform(.identity);if motion.tab != 0 {motion.page(self,0)};quick=false;reading=false;held=false;glassUI.clear();showVerse(false)}
        sideLyric()
        startScene(show)
        showControls(show)
        if !show {browseIndex=nil;verseIndex=nil;releaseScratch()}
        if show {toast?.orderOut(nil)}
        if show && connected {lastRead = .distantPast}
        if show && phoneIcon.opacity>0 {previewText = phone.preview()}
        if !show && phoneIcon.opacity>0 {phone.clear()}
        tick?.invalidate();tick=nil
        if show {
            refresh()
            tick = Timer.scheduledTimer(withTimeInterval:0.25,repeats:true) { [weak self] _ in self?.refresh() }
            tick?.tolerance=0.035
        }
        animate()
        reshape(show)
    }
    func reshape(_ show:Bool){
        let start = shell.presentation()?.path ?? shell.path
        let end = path(show)
        let fade = body.presentation()?.opacity ?? body.opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shell.path = end
        for m in [cutout,glassClip,rim] {m.path = end}
        body.opacity = show ? 1 : 0
        if !reduced {
            let anim = CABasicAnimation(keyPath:"path")
            anim.fromValue = start
            anim.toValue = end
            anim.duration = (show ? 0.34 : 0.26)*motion.dt
            anim.timingFunction = CAMediaTimingFunction(controlPoints:0.2,0.86,0.22,1)
            shell.add(anim,forKey:"size")
            for m in [cutout,glassClip,rim] {m.add(anim,forKey:"size")}
            let f = CABasicAnimation(keyPath:"opacity")
            f.fromValue = fade
            f.toValue = body.opacity
            f.duration = show ? 0.18 : 0.07
            f.beginTime = CACurrentMediaTime() + (show ? 0.10 : 0)
            f.fillMode = .backwards
            body.add(f,forKey:"fade")
        } else {shell.removeAllAnimations(); body.removeAllAnimations()}
        CATransaction.commit()
        updateTrackingAreas()
    }
    let sound = Volume()
    let cover = CALayer(), titleText = CATextLayer(), artistText = CATextLayer(), lyric = CATextLayer(), nextLine = CATextLayer()
    let fill = CALayer(), cat = CALayer(), mood = CATextLayer(), lyricsButton = CATextLayer()
    let hud = CALayer(), level = CALayer(), percent = CATextLayer(), speaker = CALayer()
    var bars:[CALayer] = []
    var song = Song(), fetch:URLSessionDataTask?, art:URLSessionDataTask?, hide:DispatchWorkItem?
    var lines:[(Double,String)] = [], plain:[String] = [], page = 0, lyricsOn = false
    var busy = false, lastRead = Date.distantPast, lastPower = Date.distantPast
    var connected = UserDefaults.standard.bool(forKey:UserDefaults.standard.string(forKey:"source") == "Spotify" ? "spotify" : "youtube")
    let queue = DispatchQueue(label:"may.spotify",autoreleaseFrequency:.workItem)
    // Accessed only on the serial player queue.
    private var reader:NSAppleScript?
    private var readerSource = ""
    private var trimTask:DispatchWorkItem?
    func releaseScratch(){
        trimTask?.cancel()
        let work = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                guard let self,!self.expanded else{return}
                self.material?.removeFromSuperview()
                self.material=nil
            }
            _ = malloc_zone_pressure_relief(nil,0)
        }
        trimTask = work
        DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+1.5,execute:work)
    }
    var testing = CommandLine.arguments.contains("--test")
    var hudVisible = false
    var height:CGFloat { expanded ? (quick ? 106 : verseOpen ? 396 : 360) : 0 }
    let gray = NSColor(white:0.81,alpha:1)
    func box(_ parent:CALayer,_ l:CALayer,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor = .clear,_ r:CGFloat = 0) {
        l.frame = CGRect(x:x,y:y,width:w,height:h)
        l.backgroundColor = color.cgColor
        l.cornerRadius = r
        l.cornerCurve = .continuous
        parent.addSublayer(l)
    }
    func text(_ parent:CALayer,_ l:CATextLayer,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ size:CGFloat,_ color:NSColor,_ value:String = "",_ center:Bool = false) {
        box(parent,l,x,y,w,size+7)
        l.contentsScale = 2
        l.font = NSFont.monospacedDigitSystemFont(ofSize:size,weight:size >= 14 ? .semibold : .medium)
        l.fontSize = size
        l.foregroundColor = color.cgColor
        l.truncationMode = .end
        l.alignmentMode = center ? .center : .left
        l.string = value
    }
    func icon(_ l:CALayer,_ name:String) {
        let img = NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:30,weight:.medium).applying(.init(paletteColors:[.white])))
        l.contents = img?.cgImage(forProposedRect:nil,context:nil,hints:nil)
        l.contentsGravity = .resizeAspect
    }
    var transport:NSView?
    var controls:[TransportButton] = []
    var lastAction = Date.distantPast
    var pinnedTab = 0
    var pinUntil = Date.distantPast
    var noteUntil = Date.distantPast
    var lastResult = ""
    func glint(_ host:CALayer){
        host.sublayers?.filter{$0.name=="frost"}.forEach{$0.removeFromSuperlayer()}
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else{return}
        let shine = CAGradientLayer()
        shine.name = "frost"
        shine.frame = host.bounds
        shine.cornerRadius = host.bounds.height/2
        shine.colors = [0.155,0.045,0.008,0.046].map{NSColor.white.withAlphaComponent($0).cgColor}
        shine.locations = [0,0.22,0.7,1]
        shine.borderWidth = 0.65
        shine.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        host.insertSublayer(shine,at:0)
    }
    func makeControls(){
        transport?.removeFromSuperview()
        controls.removeAll()
        let rect = NSRect(x:111,y:top+48,width:136,height:36)
        let base = NSView(frame:NSRect(origin:.zero,size:rect.size))
        let outer:NSView
        if #available(macOS 26.0,*), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            let glass = NSGlassEffectView(frame:rect)
            glass.style = .regular
            glass.cornerRadius = 18
            glass.contentView = base
            outer = glass
        } else {
            base.frame = rect
            base.wantsLayer = true
            base.layer?.backgroundColor = NSColor(white:0.15,alpha:1).cgColor
            base.layer?.cornerRadius = 18
            outer = base
        }
        outer.appearance = NSAppearance(named:.darkAqua)
        addSubview(outer)
        base.wantsLayer = true
        if let l = base.layer {glint(l)}
        transport = outer
        outer.isHidden = true
        for i in 0...2 {
            let b = TransportButton(frame:NSRect(x:CGFloat(3+44*i),y:3,width:42,height:30))
            b.centerKey = i==1
            b.tag = i
            b.isBordered = false
            b.title = ""
            b.setButtonType(.momentaryChange)
            b.imagePosition = .imageOnly
            b.imageScaling = .scaleNone
            b.contentTintColor = .white
            b.focusRingType = .none
            b.wantsLayer = true
            b.target = self
            b.action = #selector(transportTap(_:))
            b.symbol(["backward.end.fill","play.fill","forward.end.fill"][i],["Bài trước","Phát","Bài tiếp theo"][i])
            base.addSubview(b)
            controls.append(b)
            b.paint()
        }
    }
    func showControls(_ show:Bool){
        guard let transport else{return}
        if !show {
            transport.isHidden = true
            controls.forEach{$0.hot=false;$0.paint()}
            return
        }
        transport.isHidden = false
        transport.alphaValue = reduced ? 1 : 0
        if !reduced {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.23
                context.timingFunction = CAMediaTimingFunction(name:.easeOut)
                transport.animator().alphaValue = 1
            }
        }
    }
    @objc func transportTap(_ b:TransportButton){
        guard expanded,controls.indices.contains(b.tag) else{return}
        if song.title.isEmpty || !connected {connect();return}
        guard Date().timeIntervalSince(lastAction)>0.23 else{return}
        lastAction = Date()
        if chrome {pinnedTab = tabID;pinUntil = Date().addingTimeInterval(12)}
        sync(["previous track","playpause","next track"][b.tag])
    }
    func feedback(_ result:String){
        lastResult = result
        let messages = ["absent":"Không có bài tiếp theo","restart":"Không có bài trước · Đã về đầu","missing":"Không tìm thấy tab YouTube","error":"Kiểm tra quyền điều khiển Chrome"]
        if let msg = messages[result] {
            artistText.string = msg
            noteUntil = Date().addingTimeInterval(2.2)
            DispatchQueue.main.asyncAfter(deadline:.now()+2.3){[weak self] in
                guard let self,self.noteUntil<Date() else{return}
                self.artistText.string = self.song.artist
            }
        }
        for delay in [0.45,1.35,2.6] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay){[weak self] in
                guard let self,self.connected,!self.busy else{return}
                self.sync()
            }
        }
    }
    func design() {
        body.sublayers = nil
        body.frame = CGRect(x:0,y:top,width:400,height:396)
        box(body,cover,34,8,68,68,NSColor(white:0.14,alpha:1),15)
        cover.masksToBounds = true
        if song.title.isEmpty || cover.contents == nil {icon(cover,"music.note")}
        text(body,titleText,118,4,202,16,.white)
        text(body,artistText,118,26,243,12,gray)
        bars = []
        for i in 0..<6 {
            let bar = CALayer()
            box(body,bar,327+CGFloat(i)*6,6,3,16,mint,1.5)
            bars.append(bar)
        }
        makeControls()
        box(body,lyricsPill,288,51,77,28,NSColor(white:0.12,alpha:1),14)
        glint(lyricsPill)
        text(body,lyricsButton,288,57,77,12,.white,"Lời bài hát",true)
        box(body,glassUI.track,35,90,330,3,NSColor(white:0.18,alpha:1),1.5)
        box(body,fill,35,90,0,3,mint,1.5)
        text(body,lyric,31,105,338,15,.white,"",true)
        text(body,nextLine,31,129,338,12,gray,"",true)
        installVerse()
        footer.setAffineTransform(.identity)
        
        box(footer,cat,33,160,48,48)
        cat.contents=glassUI.kitten()
        glassUI.install(self)
        text(footer,clock,82,166,68,17,.white)
        text(footer,power,149,169,78,13,mint)
        text(footer,mood,82,189,156,11,gray)
        box(footer,focusPill,241,170,125,36,mint.withAlphaComponent(0.15),18)
        glint(focusPill)
        text(footer,action,241,179,125,14,mint,"",true)
        buildHUD()
        decorate()
        copyArt()
        updateSong()
    }
    var reduced:Bool { economy || gaming || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    func animate() {
        compactSky()
        if reduced {body.setAffineTransform(.identity);cat.setAffineTransform(.identity);motion.mascot.removeAllAnimations()}
        mini.opacity = expanded || song.title.isEmpty ? 0 : 1
        (expanded ? tiny : bars).forEach{$0.removeAllAnimations()}
        for (i,b) in (expanded ? bars : tiny).enumerated() {
            b.removeAllAnimations()
            b.transform = CATransform3DMakeScale(1,song.playing ? 0.65 : 0.22,1)
            if song.playing && !reduced {
                let a = CAKeyframeAnimation(keyPath:"transform.scale.y")
                a.preferredFrameRateRange = CAFrameRateRange(minimum:24,maximum:30,preferred:30)
                let heights:[Double] = [0.62,0.95,1.18,0.91,0.64]
                let peak = expanded ? 1.14 : heights[i%heights.count]
                a.values = [0.24,peak*0.82,0.40,peak,0.24]
                a.duration = gaming ? 2.4 : 0.74 + Double(i%4)*0.13
                a.timeOffset = Double(i)*0.31
                a.calculationMode = .cubic
                a.repeatCount = .infinity
                b.add(a,forKey:"wave")
            }
        }
        studyBar()
        cat.isHidden = !enabled("cat") || gaming
        cat.opacity=night ? 0.72 : 1
        cat.contents=motion.pose(self,motion.opt.pet ? (night ? 1:sceneStyle==8 ? 3:0):0)
        cat.removeAllAnimations()
        if expanded && !quick && !reduced && !night && enabled("cat") {
            let a = CABasicAnimation(keyPath:"transform.translation.y")
            a.fromValue = 0
            a.toValue = -3
            a.autoreverses = true
            a.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            a.repeatCount = .infinity
            a.duration = deadline == nil ? 1.35 : 0.8
            cat.add(a,forKey:"breathe")
        }
    }
    func buildHUD(){
        guard let root = superview?.layer else{return}
        hud.sublayers = nil
        box(root,hud,160+200-gap/2-218,0,220,top,.black,13)
        hud.zPosition = 10
        hud.maskedCorners = [.layerMinXMaxYCorner]
        hud.opacity = 0
        box(hud,speaker,12,(top-17)/2,17,17)
        motion.build(self)
        box(hud,level,38,top/2-2,0,4,mint,2)
        text(hud,percent,138,top/2-8,45,12,.white,"",true)
    }
    func volumeHUD(_ v:Float, light:Bool = false) {
        hide?.cancel()
        let fresh = !hudVisible
        hudVisible = true;studyBar()
        hideSide()
        wings[0].isHidden = true
        let d = reduced ? 0.0 : 0.16
        CATransaction.begin()
        CATransaction.setAnimationDuration(d)
        tile.opacity = 0
        tile.transform = CATransform3DMakeScale(0.45,0.45,1)
        icon(speaker,light ? "sun.max.fill" : v==0 ? "speaker.slash.fill" : v<0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill")
        level.backgroundColor = light ? NSColor(srgbRed:1,green:0.79,blue:0.37,alpha:1).cgColor : (tiny.first?.backgroundColor ?? mint.cgColor)
        level.frame = CGRect(x:38,y:top/2-2,width:86*CGFloat(v),height:4)
        percent.string = "\(Int((v*100).rounded()))%"
        phoneIcon.isHidden = true
        hud.opacity = 1
        motion.show(self,v,light,fresh)
        if fresh && !reduced {
            let a = CABasicAnimation(keyPath:"transform")
            a.fromValue = CATransform3DScale(CATransform3DMakeTranslation(84,0,0),0.23,0.94,1)
            a.toValue = CATransform3DIdentity
            a.duration = 0.24
            a.timingFunction = CAMediaTimingFunction(controlPoints:0.16,0.9,0.28,1)
            hud.add(a,forKey:"slide")
        }
        if light && !reduced {
            let spin = CABasicAnimation(keyPath:"transform.rotation.z")
            spin.fromValue = -0.45
            spin.toValue = 0
            spin.duration = 0.26
            speaker.add(spin,forKey:"turn")
        }
        CATransaction.commit()
        let work = DispatchWorkItem { [weak self] in
            guard let self else{return}
            self.hudVisible = false;self.studyBar()
            self.sideLyric()
            self.skyState = ""
            self.compactSky()
            CATransaction.begin()
            CATransaction.setAnimationDuration(d)
            self.hud.opacity = 0
            if !self.reduced {
                let a = CABasicAnimation(keyPath:"transform")
                a.toValue = CATransform3DScale(CATransform3DMakeTranslation(84,0,0),0.23,0.94,1)
                a.duration = d
                self.hud.add(a,forKey:"slide")
            }
            self.phoneIcon.isHidden = false
            self.tile.opacity = 1
            self.tile.transform = CATransform3DIdentity
            CATransaction.commit()
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5,execute:work)
    }
    func updateSong() {
        badge.string = chrome ? "YT" : "SP"
        let provider = chrome ? "YouTube" : "Spotify"
        titleText.string = song.title.isEmpty ? (connected ? "Mở bài trên "+provider : "Kết nối "+provider) : song.title
        artistText.string = song.title.isEmpty ? "Nhấn bìa để mở · Chuột phải đổi nguồn" : song.artist
        if controls.count==3 {
            controls[1].symbol(song.playing ? "pause.fill":"play.fill",song.playing ? "Tạm dừng":"Phát")
        }
        animate()
    }
    func sync(_ command:String = "") {
        guard !testing, connected else {return}
        if busy {
            if !command.isEmpty {DispatchQueue.main.asyncAfter(deadline:.now()+0.2){ [weak self] in self?.sync(command) }}
            return
        }
        let yt = chrome, direct = available, target = tabID
        let pin = pinUntil>Date() ? pinnedTab : 0
        let source = pin>0 ? chromeScript.replacingOccurrences(of:"if infoText contains",with:"if (id of candidate as text) is \"\(pin)\" then return {link,labelText,infoText,id of candidate}\n                        if infoText contains") : chromeScript
        if yt && !direct && command.hasPrefix("seek:") {return}
        if yt && !direct && !command.isEmpty {mediaKey(command)}
        lastRead = Date()
        guard !NSRunningApplication.runningApplications(withBundleIdentifier:yt ? "com.google.Chrome" : "com.spotify.client").isEmpty else {
            if !song.title.isEmpty { accept(Song()) }
            return
        }
        busy = true
        queue.async {
            var err:NSDictionary?
            var outcome = ""
            if yt && direct && !command.isEmpty {
                outcome = chromeAction(command,target)
                Thread.sleep(forTimeInterval:command=="playpause" ? 0.10 : 0.32)
            }
            if !yt && !command.isEmpty {
                NSAppleScript(source:"tell application \"Spotify\" to "+command)?.executeAndReturnError(&err)
                Thread.sleep(forTimeInterval:0.15)
            }
            let script = yt ? source : scriptSource
            if self.reader == nil || self.readerSource != script {
                self.readerSource = script
                self.reader = NSAppleScript(source:script)
            }
            let r = self.reader?.executeAndReturnError(&err)
            if err != nil {self.reader = nil}
            var s = Song()
            let data = yt ? chromeSong(r) : (Song(),true,0)
            if yt {
                s = data.0
                if !data.1 {s.playing = chromeAudible()}
            } else if let r, r.numberOfItems == 7 {
                s = Song(title:r.atIndex(1)?.stringValue ?? "",artist:r.atIndex(2)?.stringValue ?? "",url:r.atIndex(3)?.stringValue ?? "",album:r.atIndex(4)?.stringValue ?? "",playing:r.atIndex(5)?.booleanValue ?? false,position:r.atIndex(6)?.doubleValue ?? 0,duration:Double(r.atIndex(7)?.int32Value ?? 0)/1000)
            }
            let timedOut = err?["NSAppleScriptErrorNumber"] as? Int == -1712
            let result = outcome
            let snapshot = s, denied = err?["NSAppleScriptErrorNumber"] as? Int == -1743
            DispatchQueue.main.async {
                self.busy = false
                guard self.chrome == yt else { self.sync(); return }
                if !command.isEmpty {self.feedback(result)}
                if timedOut {return}
                self.available = data.1
                self.tabID = data.2
                self.accept(snapshot)
                if denied {
                    self.connected = false
                    self.titleText.string = "Cần quyền Tự động hóa"
                    self.artistText.string = "Cài đặt → Quyền riêng tư & Bảo mật"
                }
            }
        }
    }
    func accept(_ s:Song) {
        defer {updateCC();sideLyric()}
        let change = (s.musicCategory && !song.musicCategory && !lyricsOn) || abs(s.duration-song.duration)>1 || (s.duration>0) != (song.duration>0) || s.title != song.title || s.artist != song.artist || s.url != song.url
        let state = s.playing != song.playing
        let jump = abs(song.time-s.time)>0.95 || s.rate != song.rate || song.mixedAudio != s.mixedAudio
        if jump || change || s.captionsOn {
            continuousRun=false;earlyOnset=nil
            if change || s.captionsOn || s.mixedAudio {ear=LyricEar();selectedWordLocale=nil} else {ear.resetSegment()}
        }
        if !change && !jump && continuousRun && !s.playing && s.duration>0 && s.position>=s.duration-2 && voiceStart != nil && gapAt==nil {
            rememberTiming(complete:true)
        }
        if change {savedPoints=[];timingKey=nil;timingComplete=false;checkVideoTiming=false;earlyOnset=nil}
        if change {
            resetSections();segment=Loop();wordTiming.removeAll();wordIndex=nil
            // Never carry an old recording's start marker into a new search.
            voiceTried=false;voiceStart=nil;analysisBegan=0
        }
        if change || jump || s.captionsOn {pausedRest=nil;waitingBeforePause=false}
        else if state && !s.playing {pausedRest=gapAt;waitingBeforePause=firstPending}
        if change || jump || state || s.captionsOn || !s.playing {
            if change || jump || state {voiceFailed=false}
            stopVoice()
            if change || (jump && s.time<2) || (state && s.time<3) {
                voiceTried=false
                voiceMessage=""
            }
            if change {voiceStart=nil;anchors.removeAll()}
        }
        let resize = song.title.isEmpty != s.title.isEmpty
        song = s
        scheduleLoop()
        if resize && !expanded {reshape(false)}
        if change || state { updateSong() }
        guard change else{follow(s);return}
        fit = CaptionFit();learned = 0
        releaseScratch()
        art?.cancel()
        fetch?.cancel()
        lyricsOn = false
        lines = []
        plain = []
        resetVerse()
        origin = "";estimated = false;borrowed = false;offset = 0
        autoLyrics()
        if motion.opt.slide && !reduced && cover.contents != nil {
            for layer in [cover,tile] where layer.superlayer != nil {
                let old=CALayer();old.frame=layer.frame;old.contents=layer.contents;old.contentsGravity=layer.contentsGravity
                old.cornerRadius=layer.cornerRadius;old.masksToBounds=true
                layer.superlayer?.addSublayer(old)
                motion.pulse(old,"transform.translation.x",[0,motion.opt.reverse ? 25:-25],0.24)
                motion.pulse(old,"transform.rotation.z",[0,-0.24],0.24)
                motion.pulse(old,"opacity",[1,0],0.24);old.opacity=0
                DispatchQueue.main.asyncAfter(deadline:.now()+0.5){old.removeFromSuperlayer()}
            }
        }
        icon(cover,"music.note")
        copyArt()
        palette()
        guard let u = URL(string:s.url), u.scheme == "https" else{return}
        art = privateSession.dataTask(with:u){data,_,_ in
            guard let data, let src = CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
                let img = CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:112] as CFDictionary) else{return}
            DispatchQueue.main.async {
                if self.song.url == s.url {
                    self.cover.contentsGravity = .resizeAspectFill
                    self.cover.contents = img
                    self.copyArt()
                    self.palette(image:img)
                    if self.motion.opt.slide && !self.reduced {
                        for item in [self.tile,self.cover] {
                            self.motion.pulse(item,"transform.scale",[0.62,1.065,1],0.37)
                        }
                    }
                }
            }
        }
        art?.resume()
    }
    var status = ""
    var generation = 0
    struct Sheet {
        var timed:[(Double,String)]
        var words:[String]
        var source:String
        var approximate = false
        var timing=[Double:[WordStamp]]()
    }
    var borrowed = false
    var approximate:Bool {estimated || ((borrowed || checkVideoTiming) && fit.shift == nil && corrections[sheetID] == nil)}
    var cache:[String:Sheet] = [:]
    var origin = "", estimated = false
    var offset = 0.0, lastWheel = Date.distantPast
    var sheetID:String { [song.url,song.title,song.artist,String(Int(song.duration))].joined(separator:"|") }
    var offsetKey:String {
        var hash:UInt64 = 14695981039346656037
        for byte in sheetID.utf8 {hash = (hash ^ UInt64(byte)) &* 1099511628211}
        return "shift." + String(hash,radix:16)
    }
    var anchors:[String:Double] = [:]
    static func retime(_ raw:[(Double,String)], _ points:[String:Double],_ duration:Double)->[(Double,String)] {
        var marks:[(Int,Double)] = []
        for i in raw.indices {
            if let v = points[String(i)],v>=0,v < duration && v > (marks.last?.1 ?? -1) {marks.append((i,v))}
        }
        guard !marks.isEmpty else{return raw}
        let first = marks[0]
        if first.0>0 {marks.insert((0,min(raw[0].0,first.1*0.4)),at:0)}
        var basis = raw
        basis.append((duration,""))
        marks.append((raw.count,duration))
        var out = raw
        for j in 1..<marks.count {
            let (a,x) = marks[j-1],(b,y) = marks[j]
            for i in a..<b {
                let f = (basis[i].0-basis[a].0)/max(0.001,basis[b].0-basis[a].0)
                out[i].0 = x+(y-x)*f
            }
        }
        return out
    }
    func anchor(_ index:Int){
        guard estimated,plain.indices.contains(index),song.duration>0 else{return}
        stopVoice()
        ear=LyricEar()
        resetSections()
        let t = min(song.duration-0.01,max(0,song.time+offset-0.02))
        for (key,value) in anchors {
            if let j = Int(key), (j<index && value>=t) || (j>index && value<=t) {anchors.removeValue(forKey:key)}
        }
        anchors[String(index)] = t
        UserDefaults.standard.set(anchors,forKey:offsetKey+".anchors")
        rebuild()
    }
    func rebuild(){
        let intro = voiceStart ?? (song.url.contains("/S-YVjeYC4T8/") ? 11.0 : min(12,song.duration*0.045))
        let raw = Self.estimate(plain,duration:song.duration,intro:intro)
        let automatic = liveMarks.filter { key,t in
            guard let i=Int(key) else{return false}
            return anchors.allSatisfy{ k,v in
                guard let j=Int(k) else{return true}
                return i>j ? t>v : i<j && t<v
            }
        }
        lines = Self.retime(raw,automatic.merging(anchors){_,manual in manual},song.duration)
    }
    func adjust(_ seconds:Double){
        defer {sideLyric()}
        guard !lines.isEmpty else{return}
        if seconds==0 {
            ear=LyricEar()
            stopVoice()
            if let key=timingKey,let db=timingDefaults {VideoTiming.write(nil,key:key,to:db);savedPoints=[]}
            timingComplete=false;earlyOnset=nil
            resetSections()
            voiceFailed=false
            if voiceStart != nil {learned=corrections[sheetID] ?? 0}
            voiceStart=nil
            voiceMarks.removeValue(forKey:sheetID)
            voiceMessage=""
        }
        if seconds==0 && estimated {
            liveMarks.removeAll()
            anchors = [:]
            UserDefaults.standard.removeObject(forKey:offsetKey+".anchors")
            rebuild()
        }
        offset = seconds == 0 ? 0 : min(120,max(-120,offset+seconds))
        UserDefaults.standard.set(offset,forKey:offsetKey)
        updateVoice()
        if expanded {refresh()}
    }
    static func nctWords(_ data:Data)->[String] {
        guard let html = String(data:data,encoding:.utf8),html.contains("Trộm Vía"),MatchKey.norm(String(html.prefix(400))).contains("vu thuy linh"),
              let a = html.range(of:"class=\"lyrics-box\""),let b = html[a.upperBound...].firstIndex(of:">"),
              let end = html[b...].range(of:"</div>") else{return []}
        let raw = String(html[html.index(after:b)..<end.lowerBound])
        return raw.replacingOccurrences(of:"<br\\s*/?>",with:"\n",options:.regularExpression).replacingOccurrences(of:"<[^>]+>",with:"",options:.regularExpression).replacingOccurrences(of:"&amp;",with:"&").components(separatedBy:.newlines).map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty}
    }
    static func estimate(_ words:[String], duration:Double, intro:Double)->[(Double,String)] {
        guard duration>30,words.count>=5 else{return []}
        let weights = words.map{min(14.0,2.5+Double($0.split(separator:" ").count))}
        let step = max(1,duration-intro-min(8,duration*0.04))/weights.reduce(0,+)
        var cursor = intro
        return zip(words,weights).map{word,w in defer{cursor += step*w};return (cursor,word)}
    }
    // Two independent matching lines are needed before moving the clock.
    struct CaptionFit {
        var index:[String:Int] = [:]
        var last = ""
        var observations:[(Int,Double)] = []
        var shift:Double?
        var matched:Int?
        mutating func prepare(_ lines:[(Double,String)]){
            self = CaptionFit()
            for (i,pair) in lines.enumerated() {
                let text = MatchKey.norm(pair.1)
                guard text.count>=12,text.split(separator:" ").count>=4 else{continue}
                index[text] = index[text] == nil ? i : -1
            }
        }
        mutating func observe(_ text:String, at time:Double,lines:[(Double,String)]){
            matched=nil
            if text.isEmpty {last="";return}
            if text==last {return}
            last = text
            let key = MatchKey.norm(text)
            guard key.count>=12,!index.isEmpty else{return}
            var found = index[key]
            if found == nil {
                for (label,i) in index where i>=0 && key.hasPrefix(label+" ") {
                    if found != nil {return}
                    found = i
                }
            }
            guard let i = found,i>=0,lines.indices.contains(i) else{return}
            let delta = time-lines[i].0
            matched=i
            guard abs(delta)<120 else{return}
            observations.removeAll{$0.0==i}
            observations.append((i,delta))
            if observations.count>5 {observations.removeFirst()}
            let cluster = observations.map{$0.1}.filter{abs($0-delta)<0.95}.sorted()
            guard cluster.count>=2 else{return}
            let n = cluster.count
            shift = (cluster[n/2]+cluster[(n-1)/2])/2
        }
    }
    var fit = CaptionFit()
    var learned:Double = 0
    var corrections:[String:Double] = [:]
    var lastCCSample:Double?
    var liveMarks:[String:Double] = [:]
    var ccTimer:Timer?
    var voiceEnabled = !UserDefaults.standard.bool(forKey:"MayVoiceOff")
    var wordsEnabled = !UserDefaults.standard.bool(forKey:"MayWordsOff")
    var nextSmart=0.0
    var smartBatch=[LyricEar.Heard]()
    var savedPoints=[VideoTiming.Point]()
    var ear=LyricEar()
    var wordFloor=0.0
    var levelOnly=false
    var speechLocale:String?
    var recognisedCount=0
    var selectedWordLocale:String?
    var voiceTask:Process?
    var voiceInput:Pipe?
    var voiceTimer:Timer?
    var voiceTried=false
    var voiceMessage=""
    var waitingBeforePause=false
    var earlyOnset:Double?
    var timingKey:String?
    var timingDefaults:UserDefaults? {testing ? testTimingDB : .standard}
    var testTimingDB:UserDefaults?
    var timingComplete=false,restoringTiming=false,continuousRun=false,checkVideoTiming=false
    var voiceMarks:[String:Double]=[:]
    var voiceStart:Double?
    var voiceReader:FileHandle?
    var voiceBuffer=""
    var firstPending=false
    var gapAt:Double?
    var gapNext:Int?
    var voiceQueue:[(String,Double)]=[]
    var voiceFailed=false
    var pausedRest:Double?
    let traceVoice=CommandLine.arguments.contains("--voice-stats")
    var voiceProbe=CommandLine.arguments.contains("--voice-check")
    var probing=false
    var waitingForVoice:Bool {firstPending || gapAt != nil}
    var analysisBegan=0.0
    var originalTiming:[(Double,String)]?
    var voiceRanges:[(Double,Double,Int)]=[]
    func stopVoice(){
        if firstPending && voiceStart==nil {voiceTried=false}
        if waitingForVoice {verseIndex=nil}
        voiceTimer?.invalidate()
        voiceTimer=nil
        continuousRun=false
        if voiceTask != nil {voiceMessage=""}
        voiceReader?.readabilityHandler=nil
        voiceReader=nil
        try? voiceInput?.fileHandleForWriting.close()
        voiceInput=nil
        voiceTask=nil
        voiceBuffer=""
        voiceQueue.removeAll()
        ear.releaseIndex();speechLocale=nil;smartBatch.removeAll();nextSmart=0
        firstPending=false
        gapAt=nil
        gapNext=nil
        probing=false
    }
    func resetSections(){
        pausedRest=nil
        if let raw=originalTiming {lines=raw}
        originalTiming=nil
        voiceRanges.removeAll()
    }
    func beginGap(_ t:Double){
        guard approximate,gapAt==nil,t>0,t<song.duration-3,
              let i=lines.lastIndex(where:{$0.0+displayShift<=t+0.18 && !$0.1.isEmpty}),
              let next=lines.indices.first(where:{$0>i && !lines[$0].1.isEmpty}) else{return}
        ear.resetWindow()
        gapAt=t
        gapNext=next
        voiceMessage="Nhạc dạo"
        verseIndex=nil
        hideSide()
    }
    func resumeLyrics(_ t:Double){
        guard let start=gapAt,let next=gapNext else{return}
        ear.resetSegment()
        if !restoringTiming && song.rate>0 {wordFloor=song.sampledAt+(t-song.position)/song.rate-0.25}
        defer {gapAt=nil;gapNext=nil;verseIndex=nil}
        voiceMessage="Đang theo dõi giọng hát"
        guard t-start>=3.5,t<song.duration-1,approximate,
              lines.indices.contains(next),anchors.isEmpty,liveMarks.isEmpty else{return}
        if voiceRanges.contains(where:{abs($0.0-start)<2 && abs($0.1-t)<2}) {return}
        var index=next
        if !restoringTiming,let j=nearReturn(t,limit:min(12,max(6,(t-start)*0.5))),
           lines[j-1].0+learned<=start+10,j>=next-1 {index=j}
        // Some LRC sheets start with parenthesized backing vocals. After a
        // real break, prefer the first lead line over skipping one short line.
        if !restoringTiming,borrowed,voiceRanges.isEmpty, next<=9,
           let lead=lines.firstIndex(where:{!$0.1.trimmingCharacters(in:.whitespacesAndNewlines).hasPrefix("(")}),
           lead>=2,abs(next-lead)<=1,abs(lines[lead].0+learned-start)<3,
           lines[lead-1].0+learned<start { index=lead }
        // Respect an already confirmed boundary on replay, including after a backwards seek.
        if voiceRanges.contains(where:{$0.2==index}) {return}
        let target=t-learned,old=lines[index].0
        guard index>0,target>lines[index-1].0+0.25 else{return}
        let stop=voiceRanges.map{$0.2}.filter{$0>index}.min() ?? lines.count
        guard index<stop else{return}
        let end=stop<lines.count ? lines[stop].0 : song.duration-learned
        let ratio=(end-target)/max(0.01,end-old)
        // A long instrumental can consume more than half the remaining track.
        // Preserve the tempo of a timed recording if the translated tail still fits.
        let fixed=stop==lines.count && !estimated && (lines.last?.0 ?? end)+target-old<end
        guard ratio>0,ratio.isFinite,ratio<=2.5,fixed || (end-target)>Double(stop-index)*0.35 else{return}
        let factor=fixed ? 1 : ratio
        if originalTiming==nil {originalTiming=lines}
        for i in index..<stop {lines[i].0=target+(lines[i].0-old)*factor}
        voiceRanges.append((start,t,index))
        rememberTiming()
        voiceMessage="Hát lại · "+Song.stamp(t)
    }
    func receiveVoice(_ event:String,_ stamp:Double){
        let time=song.position+(stamp-song.sampledAt)*song.rate
        guard time>=0,time<song.duration else{return}
        if traceVoice {print("section",event,Song.stamp(time));fflush(stdout)}
        switch event {
        case "start":
            if firstPending && chrome && !song.mixedAudio && analysisBegan<12 {
                earlyOnset=time
            }
            if let gap=gapAt,time>gap {resumeLyrics(time)}
            else if firstPending {alignVoice(time)}
            else {recoverRest(time)}
            firstPending=false
            voiceMessage="Đang theo dõi giọng hát"
        case "quiet":
            // A pause or a slow network lookup can push startup past 12 s.
            // Re-arm only after sustained silence near the expected intro.
            if estimated && voiceStart==nil && analysisBegan<18 && time<24 &&
                time-analysisBegan>=3 && !lines.isEmpty && time<lines[min(2,lines.count-1)].0+3 {
                firstPending=true;verseIndex=nil
            }
            detectQuietSeek(time)
        case "gap":beginGap(time)
        case "return":
            if gapAt != nil {resumeLyrics(time)} else {recoverRest(time)}
        default:break
        }
    }
    func alignVoice(_ onset:Double){
        guard approximate,onset>=0,onset<song.duration-8,
              let first=lines.first(where:{!$0.1.isEmpty}) else{return}
        if estimated {
            guard anchors.isEmpty,liveMarks.isEmpty else{return}
            voiceStart=onset
            rebuild()
        } else if borrowed || checkVideoTiming {
            guard let end=lines.last(where:{!$0.1.isEmpty}),end.0+onset-first.0 < song.duration+0.5 else{return}
            if checkVideoTiming && onset<first.0-4 {return}
            voiceStart=onset
            learned=onset-first.0
        } else {return}
        if voiceMarks.count>=12,let k=voiceMarks.keys.first {voiceMarks.removeValue(forKey:k)}
        voiceMarks[sheetID]=onset
        rememberTiming()
        voiceMessage="Giọng hát · "+Song.stamp(onset)
        verseIndex=nil
    }
    func updateVoice(){
        guard #available(macOS 14.2,*), !testing,!gaming,voiceEnabled,!sideSleeping,connected,!song.mixedAudio,
            song.playing,song.duration>30,song.rate>0,!ignored else {
            stopVoice();return
        }
        let probe=probing || (voiceProbe && MatchKey(song,yt:chrome).auto)
        // A levels-only tap skips SoundAnalysis, dictation and the Whisper buffer.
        let preparing=chrome && lyricsOn && lines.isEmpty && fetch != nil && song.time<12
        let alignment = !timingComplete && !song.captionsOn && (probe || preparing || listenWords || (lyricsOn && approximate && !lines.isEmpty && (!estimated || (anchors.isEmpty && liveMarks.isEmpty))))
        let meter = !alignment
        guard alignment || (motion.opt.waves && !reduced && MatchKey(song,yt:chrome).auto) else{
            stopVoice();return
        }
        let useSpeech = alignment && !probe && (listenWords || (preparing && wordsEnabled && !economy))
        if !preparing && !approximate {firstPending=false}
        if !lines.isEmpty && useSpeech && selectedWordLocale==nil {selectedWordLocale=wordLocale}
        let wanted=useSpeech ? (selectedWordLocale ?? "vi_VN"):nil
        if voiceTask != nil && (speechLocale != wanted || meter != levelOnly) {
            let waiting=firstPending
            let rest=gapAt
            stopVoice()
            waitingBeforePause=waiting
            pausedRest=rest
        }
        if alignment,!probe,!chrome,voiceStart==nil,let saved=voiceMarks[sheetID]{alignVoice(saved)}
        if voiceTask != nil {
            let pending=voiceQueue
            voiceQueue.removeAll(keepingCapacity:true)
            for (event,stamp) in pending {receiveVoice(event,stamp)}
            requestSmart()
            return
        }
        guard probe || (!voiceFailed && song.time<song.duration-4) else{return}
        guard let exe=Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("MayVoice") else{return}
        let job=Process(),out=Pipe(),control=Pipe()
        job.executableURL=exe
        speechLocale=wanted;recognisedCount=0;levelOnly=meter
        wordFloor=ProcessInfo.processInfo.systemUptime-0.3
        job.arguments=[chrome ? "com.google.Chrome" : "com.spotify.client"]+(meter ? ["levels"]:(speechLocale.map{[$0]} ?? []))
        job.standardOutput=out
        job.standardInput=control
        job.standardError=FileHandle.nullDevice
        firstPending = alignment && !probe && (preparing || approximate) && voiceStart==nil && ((!voiceTried && song.time<12) || waitingBeforePause)
        waitingBeforePause=false
        continuousRun = alignment && !probe && song.time<8 && (firstPending || voiceStart != nil)
        if probe {voiceProbe=false} else {voiceTried=true}
        probing=probe
        analysisBegan=song.time
        voiceTask=job
        if let rest=pausedRest,!probe {
            pausedRest=nil
            firstPending=false
            beginGap(rest)
        }
        voiceInput=control
        voiceMessage=meter ? "Đang đo sóng âm" : (firstPending ? "Đang dò giọng hát" : "Đang theo dõi giọng hát")
        let reader=out.fileHandleForReading
        voiceReader=reader
        reader.readabilityHandler={ [weak self,weak job] handle in
            let chunk=handle.availableData
            if chunk.isEmpty {handle.readabilityHandler=nil}
            DispatchQueue.main.async {
                guard let self,let job,self.voiceTask===job else{return}
                if chunk.isEmpty {
                    self.stopVoice()
                    self.voiceFailed = !probe
                    self.voiceMessage="Đã dừng dò giọng hát"
                    self.sideLyric()
                    return
                }
                self.voiceBuffer+=String(decoding:chunk,as:UTF8.self)
                while let newline=self.voiceBuffer.firstIndex(of:"\n"){
                    let row=String(self.voiceBuffer[..<newline])
                    self.voiceBuffer.removeSubrange(...newline)
                    let fields=row.split(separator:" ")
                    if fields.first=="level" {
                        if fields.count==2,let rms=Double(fields[1]) {
                            if self.traceVoice && self.motion.lastLevel==0 && rms>0.01 {print("audio levels active");fflush(stdout)}
                            self.motion.sound(self,rms)
                        }
                        continue
                    }
                    if fields.first=="smart" {self.smartBatch.removeAll();continue}
                    if fields.first=="ai" {
                        if fields.count==3,self.smartBatch.count<80,let t=Double(fields[1]),t.isFinite,
                           let data=Data(base64Encoded:String(fields[2])),let w=String(data:data,encoding:.utf8) {
                            self.smartBatch.append(.init(word:w,time:t))
                        }
                        continue
                    }
                    if fields.first=="done" {
                        self.acceptSmart(self.smartBatch);self.smartBatch.removeAll();continue
                    }
                    if fields.first=="word" {
                        if !probe,fields.count==3,let stamp=Double(fields[1]),stamp.isFinite {
                            self.recognisedCount+=1
                            if self.traceVoice && self.recognisedCount%10==1 {print("word count",self.recognisedCount);fflush(stdout)}
                            self.acceptWord(fields[2],stamp)
                        }
                        continue
                    }
                    if probe {print("voice-check",row);fflush(stdout)}
                    guard fields.count==2,let stamp=Double(fields[1]),stamp.isFinite else{
                        self.stopVoice()
                        self.voiceFailed = !probe
                        self.voiceMessage=["silent","access"].contains(row) ? "Kiểm tra quyền ghi âm thanh hệ thống" : "Chưa xác định được giọng hát"
                        self.sideLyric()
                        return
                    }
                    if !probe {
                        if self.voiceQueue.count<8 {self.voiceQueue.append((String(fields[0]),stamp))}
                        self.sync()
                    }
                }
            }
        }
        do{try job.run()}catch{stopVoice();voiceFailed=true;voiceMessage="Không mở được bộ dò giọng";return}
        let until=ProcessInfo.processInfo.systemUptime+(probe ? 36 : 2400)
        voiceTimer=Timer.scheduledTimer(withTimeInterval:1.3,repeats:true){[weak self] _ in
            guard let self else{return}
            if self.continuousRun && self.song.time>=self.song.duration-2 && self.voiceStart != nil && self.gapAt==nil {
                self.rememberTiming(complete:true)
                self.continuousRun=false
            }
            if ProcessInfo.processInfo.systemUptime>=until || self.song.time>=self.song.duration {
                self.stopVoice()
                self.voiceFailed = !probe
                self.sideLyric()
            }else if !self.expanded{self.sync()}
        }
        voiceTimer?.tolerance=0.12
    }
    func updateCC(){
        updateVoice()
        let needed = chrome && lyricsOn && song.playing && song.captionsOn && !lines.isEmpty && (estimated || origin=="LRCLIB") && !song.playahMV && !testing
        if !needed {ccTimer?.invalidate();ccTimer=nil;lastCCSample=nil;return}
        guard ccTimer==nil else{return}
        ccTimer=Timer.scheduledTimer(withTimeInterval:0.72,repeats:true){[weak self] _ in
            guard let self,!self.expanded else{return}
            self.sync()
        }
        ccTimer?.tolerance=0.06
    }
    func follow(_ s:Song){
        guard chrome,lyricsOn,!s.playahMV,(estimated || origin=="LRCLIB"),s.playing,s.rate>0,!lines.isEmpty else{return}
        if s.captionsOn && originalTiming != nil {resetSections();fit.prepare(lines);timingComplete=false}
        let dt = s.position-(lastCCSample ?? -100)
        lastCCSample=s.position
        // Do not treat text already on screen after a seek as a fresh onset.
        if s.cueStart == nil && (dt<=0 || dt>1.35*s.rate) {fit.last=s.caption;return}
        let onset=s.cueStart ?? (s.position-dt/2)
        guard onset>=0,onset<song.duration else{return}
        fit.observe(s.caption,at:onset,lines:lines)
        if estimated {
            guard let i=fit.matched,plain.indices.contains(i),anchors[String(i)]==nil else{return}
            let key=String(i)
            guard liveMarks.allSatisfy({ k,t in
                guard let j=Int(k) else{return false}
                return i==j || (i>j ? onset>t : onset<t)
            }) else{return}
            liveMarks[key]=onset
            rebuild()
            return
        }
        if let correction=fit.shift, let first=lines.first(where:{!$0.1.isEmpty}),first.0+correction >= -0.5 {
            learned = correction
            if corrections.count>=6,corrections[sheetID]==nil,let first = corrections.keys.first {corrections.removeValue(forKey:first)}
            corrections[sheetID] = correction
        }
    }
    static func videoCut(_ title:String)->Bool{
        let name=" "+MatchKey.norm(title)+" "
        return [" music video "," mv "," official video "].contains{ name.contains($0) }
    }
    func applySheet(_ value:Sheet){
        defer {updateCC();sideLyric()}
        // Reuse the stream across provisional and final sheets so that a
        // vocal transition during the lookup cannot fall between two taps.
        let reuse=chrome && voiceTask != nil && !probing && gapAt==nil && voiceStart==nil && (firstPending || earlyOnset != nil)
        if !reuse {stopVoice()}
        resetSections()
        voiceFailed=false
        lastCCSample=nil
        liveMarks.removeAll()
        voiceStart=nil
        let id = sheetID
        releaseScratch()
        fetch = nil
        if cache.count>=2,let first = cache.keys.first {cache.removeValue(forKey:first)}
        cache[id] = value
        resetVerse()
        ear=LyricEar();savedPoints=[]
        selectedWordLocale=nil
        wordTiming=value.timing
        origin = value.source
        borrowed = value.approximate
        timingComplete=false
        checkVideoTiming=chrome && !song.playahMV && value.source=="LRCLIB" && !value.timed.isEmpty && !borrowed && Self.videoCut(song.title)
        timingKey=chrome && (borrowed || value.timed.isEmpty || checkVideoTiming) ? VideoTiming.key(song,value) : nil
        anchors.removeAll()
        lines = value.source.hasPrefix("LRCLIB") && !value.approximate ? Self.withRests(value.timed) : value.timed
        plain = value.words
        estimated = lines.isEmpty && !plain.isEmpty && song.duration>30 && plain.count>=5
        if estimated {
            anchors = UserDefaults.standard.dictionary(forKey:offsetKey+".anchors") as? [String:Double] ?? [:]
            rebuild()
        }
        learned = 0
        fit = CaptionFit()
        if chrome && estimated {fit.prepare(lines)}
        if chrome && !song.playahMV && !estimated && origin=="LRCLIB" {
            fit.prepare(lines)
            learned = corrections[id] ?? 0
        }
        offset = UserDefaults.standard.double(forKey:offsetKey)
        if traceVoice {print("sheet",origin,lines.count,approximate,"manual",offset);fflush(stdout)}
        if approximate {
            restoreTiming()
            if voiceStart==nil,let t=earlyOnset,autoMapAllowed {alignVoice(t)}
            if voiceStart != nil {firstPending=false}
        }
        page = 0
    }
    // With approximate timings a blank cue can be inferred from a long line-to-line interval.
    static func withRests(_ raw:[(Double,String)])->[(Double,String)] {
        var result:[(Double,String)]=[]
        for (t,word) in raw {
            if let last=result.last,!last.1.isEmpty,!word.isEmpty {
                let tail=min(10.0,max(5.0,2.3+Double(last.1.split(separator:" ").count)*0.62))
                if t-last.0 >= max(12,tail+5) { result.append((last.0+tail,"")) }
            }
            result.append((t,word))
        }
        return result
    }
    // Match the rest boundary, not the closest syllable (which can be a later short line).
    func nearReturn(_ at:Double,limit:Double)->Int? {
        guard borrowed || checkVideoTiming else{return nil}
        let local=at-learned
        return lines.indices.filter { i in
            i>=2 && !lines[i].1.isEmpty && lines[i-1].1.isEmpty &&
            local-lines[i-1].0>=3 && abs(lines[i].0-local)<=limit
        }.min {abs(lines[$0].0-local)<abs(lines[$1].0-local)}
    }
    func recoverRest(_ at:Double){
        guard approximate,let j=nearReturn(at,limit:8),
              analysisBegan<=at-2.0 else{return}
        gapAt=lines[j-1].0+learned
        gapNext=j
        resumeLyrics(at)
    }
    func detectQuietSeek(_ at:Double){
        guard !firstPending,(borrowed || checkVideoTiming),gapAt==nil,
              let i=lines.indices.last(where:{lines[$0].0+learned<=at && lines[$0].1.isEmpty}),
              i>0,i+1<lines.count,!lines[i+1].1.isEmpty,
              lines[i+1].0+learned>=at-1.5 else{return}
        gapAt=lines[i].0+learned
        gapNext=i+1
        voiceMessage="Nhạc dạo"
        verseIndex=nil
        hideSide()
    }
    static func reference(_ rows:[[String:Any]],_ s:Song,_ key:MatchKey,_ words:[String])->Sheet? {
        guard s.duration>60,!s.playahMV,!key.artist.isEmpty else{return nil}
        func creditsKey(_ name:String)->String {
            MatchKey.norm(name).replacingOccurrences(of:" x ",with:" ")
        }
        let artist=creditsKey(key.artist), track=MatchKey.norm(key.track)
        let credits=Set(MatchKey.norm(s.title+" "+key.artist).split(separator:" "))
        func sameRecording(_ row:[String:Any])->Bool {
            let name=row["trackName"] as? String ?? ""
            let by=creditsKey(row["artistName"] as? String ?? "")
            return MatchKey.norm(name)==track && MatchKey.versions(s.title)==MatchKey.versions(name)
                && (by==artist || (by.hasPrefix(artist+" ") && Set(by.split(separator:" ")).isSubset(of:credits)))
        }
        var words=words
        if words.isEmpty,let baseline = rows.first(where:{sameRecording($0) && $0["syncedLyrics"] as? String == nil && abs(($0["duration"] as? Double ?? 0)-s.duration)<min(45,s.duration*0.15)}) {
            words=(baseline["plainLyrics"] as? String ?? "").components(separatedBy:.newlines).filter{!$0.isEmpty}
        }
        func grams(_ a:[String])->Set<String>{
            let tokens = MatchKey.norm(a.joined(separator:" ")).split(separator:" ")
            guard tokens.count>=20 else{return []}
            return Set((2..<tokens.count).map{tokens[($0-2)...$0].joined(separator:" ")})
        }
        var baseline:Set<String>?
        var best:Sheet?, distance = min(360,s.duration*0.78)
        for row in rows {
            guard let raw = row["syncedLyrics"] as? String,let d = row["duration"] as? Double,
                  abs(d-s.duration)<distance,abs(d-s.duration)>=4,
                  sameRecording(row) else{continue}
            let sheet = parseLRC(raw).filter{$0.0.isFinite && $0.0>=0}
            guard sheet.count>=5,sheet.count<=700,let end=sheet.last,end.0<=s.duration+1 else{continue}
            // An MV may be the only result without an album-length plain sheet.
            // Require exact credits, a matching version and a credible timed track.
            if words.isEmpty {
                guard s.youtubeID != nil,creditsKey(row["artistName"] as? String ?? "")==artist,
                      d>45,d<s.duration,sheet.count>=10,end.0<=d+2 else{continue}
                best=Sheet(timed:withRests(sheet),words:sheet.map{$0.1},source:"LRCLIB",approximate:true)
                distance=abs(d-s.duration)
                continue
            }
            if baseline==nil {baseline=grams(words)}
            guard let a=baseline,!a.isEmpty else{continue}
            let b=grams(sheet.map{$0.1})
            guard Double(a.intersection(b).count)/Double(max(a.count,b.count))>=0.68 else{continue}
            best=Sheet(timed:withRests(sheet),words:words,source:"LRCLIB",approximate:true)
            distance=abs(d-s.duration)
        }
        return best
    }
    // Start tracking vocals when the first plain sheet arrives. Continue looking
    // for precise timestamps without restarting the analyzer on identical text.
    func finishFallback(_ value:Sheet){
        if estimated && value.timed.isEmpty && plain == value.words {
            fetch=nil;origin=value.source;cache[sheetID]=value;return
        }
        applySheet(value)
    }
    func searchLyrics(_ attempt:Int = 0, backup:Sheet? = nil) {
        let key = MatchKey(song,yt:chrome), s = song, token = generation
        if attempt==0,let hit = cache[sheetID],!s.captionsOn || hit.source=="Phụ đề YouTube" {applySheet(hit);return}
        if attempt==0 && chrome && available && !s.playahMV && s.duration>0 && tabID>0 {
            let target = tabID
            queue.async {
                let cues = nativeCues(target,s)
                DispatchQueue.main.async {
                    guard self.generation==token,self.lyricsOn,!cues.isEmpty,self.song.url==s.url,self.origin != "LRC cá nhân" else{return}
                    self.generation += 1
                    self.fetch?.cancel()
                    self.applySheet(Sheet(timed:cues,words:cues.map{$0.1},source:"Phụ đề YouTube"))
                }
            }
        }
        let mv = s.url.contains("/S-YVjeYC4T8/")
        let special = mv || (MatchKey.norm(key.track)=="trom via" && MatchKey.norm(key.artist).contains("vu thuy linh") && s.duration>205 && s.duration<255 && MatchKey.versions(s.title).isEmpty)
        let title = special ? "Trộm Vía" : key.track
        let artist = special ? "Vũ Thùy Linh" : key.artist
        guard !title.isEmpty else {status="Chưa rõ tên bài";return}
        var providers:[(String,URL)] = []
        var u = URLComponents(string:"https://lrclib.net/api/search")!
        if s.playahMV {
            u.queryItems = [URLQueryItem(name:"track_name",value:"The Playah")]
            if let url = u.url {providers.append(("LRCLIB",url))}
        } else if !artist.isEmpty {
            u.queryItems = [URLQueryItem(name:"track_name",value:title),URLQueryItem(name:"artist_name",value:artist)]
            if let url = u.url {providers.append(("LRCLIB",url))}
            if artist != s.artist && !s.artist.isEmpty && s.artist != "YouTube · Chrome" && MatchKey.norm(artist).contains(MatchKey.norm(s.artist)) {
                u.queryItems=[URLQueryItem(name:"track_name",value:title),URLQueryItem(name:"artist_name",value:s.artist)]
                if let url=u.url {providers.append(("LRCLIB",url))}
            }
        }
        u.queryItems = [URLQueryItem(name:"q",value:MatchKey.norm(title+" "+artist))]
        if let url = u.url {providers.append(("LRCLIB",url))}
        if !s.playahMV && !artist.isEmpty && !special {
            u.queryItems = [URLQueryItem(name:"track_name",value:title)]
            if let url = u.url {providers.append(("LRCLIB",url))}
        }
        if special {providers.append(("NhacCuaTui",URL(string:"https://www.nhaccuatui.com/song/MKB54UWAS74y")!))}
        if !s.playahMV && !artist.isEmpty && !artist.contains("/") && !title.contains("/") && MatchKey.versions(s.title).isEmpty {
            var api = URLComponents(string:"https://api.lyrics.ovh")!
            api.path = "/v1/"+artist+"/"+title
            if let url = api.url {providers.append(("Lyrics.ovh",url))}
        }
        guard attempt < providers.count else {
            fetch=nil
            if let backup {finishFallback(backup)}
            else {status = "Chưa có lời khớp với bản này";origin = "Đã tìm xong";stopVoice()}
            return
        }
        let (source,url) = providers[attempt]
        if lines.isEmpty {origin = source;status = "Đang tìm lời…"}
        var req = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:5)
        req.setValue("MayNotch/4.3",forHTTPHeaderField:"User-Agent")
        fetch = privateSession.dataTask(with:req){data,response,error in
            guard (error as? URLError)?.code != .cancelled else{return}
            var result:Sheet?
            if let data,data.count<2_000_000,(response as? HTTPURLResponse)?.statusCode == 200 {
                if source=="LRCLIB",let rows = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
                    let ranked = rows.map{(key.score($0,s),$0)}.filter{$0.0>=0}.sorted{$0.0>$1.0}
                    for (_,row) in ranked {
                        var timing=[Double:[WordStamp]]()
                        let lrc = parseLRC(row["syncedLyrics"] as? String ?? "",&timing).filter{$0.0.isFinite && $0.0>=0}
                        var words = (row["plainLyrics"] as? String ?? "").components(separatedBy:.newlines).filter{!$0.isEmpty}
                        if words.isEmpty {words = lrc.map{$0.1}.filter{!$0.isEmpty}}
                        guard !words.isEmpty else{continue}
                        if lrc.count>2 && s.duration>0 && (s.playahMV || abs((row["duration"] as? Double ?? 0)-s.duration)<4) {
                            result = Sheet(timed:LyricClock.align(lrc,song:s),words:words,source:s.playahMV ? "LRCLIB · MV" : source,timing:timing)
                            break
                        }
                        if result==nil {result = Sheet(timed:[],words:words,source:source)}
                    }
                    if result?.timed.isEmpty != false,let reference = Island.reference(rows,s,key,result?.words ?? []) {
                        result = reference
                    }
                } else if source=="NhacCuaTui" {
                    let words = Island.nctWords(data)
                    if words.count>=5 {result = Sheet(timed:[],words:words,source:source)}
                } else if source=="Lyrics.ovh",let obj = try? JSONSerialization.jsonObject(with:data) as? [String:Any],let raw = obj["lyrics"] as? String {
                    let words = raw.components(separatedBy:.newlines).map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty && !$0.hasPrefix("Paroles de la chanson")}
                    if words.count>=5 && words.count<=600 {result = Sheet(timed:[],words:words,source:source)}
                }
            }
            let chosen = result
            DispatchQueue.main.async {
                guard self.generation==token,self.lyricsOn else{return}
                if let chosen, !chosen.timed.isEmpty && !chosen.approximate {self.applySheet(chosen)}
                else if let chosen,chosen.approximate && attempt==0 {self.searchLyrics(attempt+1,backup:chosen)}
                else if let chosen,chosen.approximate || source != "LRCLIB" {self.finishFallback(chosen)}
                else if let backup, source=="LRCLIB" && attempt>0 && (attempt+1>=providers.count || providers[attempt+1].0 != "LRCLIB") {self.finishFallback(backup)}
                else {
                    if backup==nil,let chosen,chosen.timed.isEmpty,chosen.words.count>=5,self.lines.isEmpty {
                        self.applySheet(chosen)
                        self.cache.removeValue(forKey:self.sheetID)
                    }
                    self.searchLyrics(attempt+1,backup:backup ?? chosen)
                }
            }
        }
        fetch?.resume()
    }

    var ignored = false
    var pendingLyrics:DispatchWorkItem?
    func autoLyrics(){
        generation += 1
        pendingLyrics?.cancel()
        fetch?.cancel()
        let key = MatchKey(song,yt:chrome)
        ignored = key.skip
        lyricsButton.isHidden = ignored
        lyricsPill.isHidden = ignored
        lyricsButton.string = key.auto ? "Lời bài hát" : "Tìm lời"
        guard key.auto && !testing && !UserDefaults.standard.bool(forKey:"manualOnly") else{return}
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.lyricsOn else{return}
            self.lyricsOn = true
            self.searchLyrics()
            self.updateVoice()
        }
        pendingLyrics = work
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45,execute:work)
    }
    func toggleLyrics(){
        defer {updateCC();sideLyric()}
        guard !song.title.isEmpty else { connect(); return }
        guard !ignored else{return}
        generation += 1
        pendingLyrics?.cancel()
        fetch?.cancel()
        lyricsOn.toggle()
        if lyricsOn && lines.isEmpty && plain.isEmpty { searchLyrics() }
    }
    let lyricsPill = CALayer()
    lazy var privateSession:URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpMaximumConnectionsPerHost=3
        return URLSession(configuration:config)
    }()
    func connect() {
        let yt = chrome
        choose(yt)
        if yt {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier:"com.google.Chrome").first {
                running.activate(options:[])
                return
            }
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.google.Chrome"),let url = URL(string:"https://www.youtube.com/") {
                NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)
            }
            return
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:yt ? "com.google.Chrome" : "com.spotify.client") {
            NSWorkspace.shared.openApplication(at:url,configuration:.init()){ _,_ in DispatchQueue.main.async{self.sync()} }
        }
    }
    override func scrollWheel(with event:NSEvent) {
        if verseOpen && !event.modifierFlags.contains(.option) && !lines.isEmpty {
            guard abs(event.scrollingDeltaY)>0.35,Date().timeIntervalSince(lastWheel)>0.12 else{return}
            lastWheel = Date()
            browseIndex = max(0,min(verseCount-1,(browseIndex ?? verseIndex ?? 0)+(event.scrollingDeltaY<0 ? 1 : -1)))
            resumeAt = Date().addingTimeInterval(3.5)
            refresh()
            return
        }
        if lyricsOn && !lines.isEmpty && abs(event.scrollingDeltaY)>0.5 && Date().timeIntervalSince(lastWheel)>0.20 {
            lastWheel = Date()
            if estimated {
                let i = lines.lastIndex{$0.0 <= song.time+offset} ?? -1
                let j = max(0,min(lines.count-1,i+(event.scrollingDeltaY<0 ? 1 : -1)))
                anchor(j)
            } else {adjust(event.scrollingDeltaY<0 ? 0.5 : -0.5)}
        } else if lyricsOn && lines.isEmpty && !plain.isEmpty && abs(event.scrollingDeltaY)>0.5 {
            page = max(0,min(plain.count-1,page+(event.scrollingDeltaY<0 ? 1 : -1)))
        }
    }
    func refresh() {
        if expanded {motion.periodic(self)}
        if Date().timeIntervalSince(lastRead)>(lyricsOn && song.duration > 0 ? 0.65 : 3) {sync()}
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let now = Date()
        clock.string = format.string(from:now)
        if now.timeIntervalSince(lastPower)>30 {power.string = battery(); lastPower = now}
        let count = completed()
        let goal=max(1,prefs.object(forKey:"goal") as? Int ?? 4)
        let name=gaming || !enabled("cat") ? "Hôm nay" : night ? "Mướp 💤" : count>=goal ? "Mướp ✨" : "Mướp"
        mood.string = name+" · "+String(count)+"/"+String(goal)+" phiên"
        action.isHidden = !enabled("study")
        focusPill.isHidden = action.isHidden
        if let deadline {
            let s = max(0,Int(ceil(deadline.timeIntervalSinceNow)))
            action.string = String(format:"■   %02d:%02d",s/60,s%60)
        } else {action.string = "▶   25 phút"}
        let t = song.time
        fill.frame = CGRect(x:35,y:90,width:330*max(0,min(1,t/max(1,song.duration)))*(song.duration>0 ? 1 : 0),height:3)
        lyricsButton.string = lyricsOn && approximate ? "Ước tính" : (lyricsOn && !plain.isEmpty && lines.isEmpty ? "Cuộn tay" : (lyricsOn ? "Lời bài hát" : "Tìm lời"))
        lyricsButton.foregroundColor = (lyricsOn ? mint : NSColor.white).cgColor
        var currentText=""
        if deadline == nil && !previewText.isEmpty {
            currentText = previewText.first ?? ""
            nextLine.string = previewText.dropFirst().joined(separator:" · ")
        } else if !lyricsOn {
            currentText = deadline == nil ? "Hôm nay mình học gì nhỉ?" : "Từng chút một, bạn làm được mà."
            nextLine.string = day.string(from:now)
        } else if waitingForVoice {
            currentText=gapAt==nil ? "Đang dò giọng hát…" : "♫  Nhạc dạo"
            nextLine.string=""
        } else if !lines.isEmpty {
            let i = lines.lastIndex{$0.0 <= t+offset-displayShift+0.025} ?? -1
            currentText = i < 0 || lines[i].1.isEmpty ? "♪" : lines[i].1
            nextLine.string = i+1 < lines.count ? lines[i+1].1 : ""
        } else if !plain.isEmpty {
            currentText = plain[page]
            nextLine.string = page+1 < plain.count ? plain[page+1] : "♪"
        } else {currentText = status; nextLine.string = origin}
        showVerse(motion.tab==0 && !quick && reading && lyricsOn && verseCount>0 && (previewText.isEmpty || deadline != nil))
        if verseOpen {drawVerse(t)}
        if expanded {glassUI.update(self,t,currentText);motion.updateStudy(self)}
        CATransaction.commit()
    }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override func mouseDown(with event:NSEvent) {
        if !expanded { setOpen(true); return }
        guard let w = window else{return}
        let p = convert(w.mouseLocationOutsideOfEventStream,from:nil)
        let y = p.y-top
        if quick && !(y>=45 && y<=85 && p.x>275) {quick=false;refresh();reshape(true);animate();return}
        if quick {toggleLyrics();refresh();return}
        if y<0 {
            if verseOpen && p.x<110 {reading=false;refresh()} else if p.x<110 {setOpen(false)}
            else if p.x>290 {held.toggle();refresh()}
            return
        }
        if motion.tab>0 {
            if y>=299 {glassUI.navigate(self,p)}else{motion.tap(self,p)}
            refresh();return
        }
        if verseOpen {
            if y<85 && p.x<110 {connect()}
            else if y<104 || y>322 && y<341 {reading=false;refresh()}
            else if y<=322 {
                if event.modifierFlags.contains(.option) && estimated {anchor(min(lines.count-1,(lines.lastIndex{$0.0<=song.time+offset} ?? -1)+1))}
                else {pickVerse(p)}
            } else if y>341 && p.x<233 {reading=false;refresh()}
            else if y>341 && enabled("study"){toggleFocus()}
            return
        }
        if y>=244 && y<299 && p.x<81 && enabled("cat") && motion.opt.pet {
            motion.petStep+=1;motion.react(self,motion.petStep%7);return
        }
        if y<71 {if p.x<110 || !connected || song.title.isEmpty {connect()} else {toggleLyrics()}}
        else if y<99 && song.duration>0 && (!chrome || available) {
            let seconds=min(song.duration-0.05,max(0,(p.x-35)/330*song.duration))
            if !testing {pinnedTab=tabID;pinUntil=Date().addingTimeInterval(8);sync(chrome ? "seek:"+String(seconds) : "set player position to "+String(seconds))}
        } else if y>=146 && y<244 {
            if estimated && event.modifierFlags.contains(.option) {anchor(min(lines.count-1,(lines.lastIndex{$0.0<=song.time+offset} ?? -1)+1))}
            else if !lyricsOn {toggleLyrics()}
            else if verseCount>0 {reading=true}
            else if !ignored {searchLyrics()}
        } else if y>=244 && y<299 && enabled("study") {toggleFocus()}
        else if y>=299 {glassUI.navigate(self,p)}
        refresh()
    }
    @objc func toggleFocus(){
            if deadline != nil {alarm?.invalidate();deadline = nil}
            else {
                phone.clear()
                deadline = Date().addingTimeInterval(1500)
                alarm = Timer.scheduledTimer(withTimeInterval:1500,repeats:false){[weak self] _ in
                    self?.deadline = nil
                    recordStudy()
                    self?.motion.celebrateUntil=Date().addingTimeInterval(5)
                    self?.animate()
                    if let v=self {v.motion.react(v,4);v.notify("Hoàn thành phiên học · Mướp chúc mừng bạn!")}
                    NSSound.beep()
                }
            }
            animate()
        refresh()
    }
}
final class FlippedRoot:NSView { override var isFlipped:Bool {true} }
final class App:NSObject,NSApplicationDelegate,NSMenuDelegate {
    let agenda=Agenda()
    var reloadCalendar:DispatchWorkItem?,lastAgenda=Date()
    var gameMenu=NSMenu(),pinMenu=NSMenu(),studyMenu=NSMenu()
    var lastAC:Bool?,lastBT:Bool?,wasLow=false
    let loopItem=NSMenuItem()
    @objc func markLoop(){
        if NSEvent.modifierFlags.contains(.option){island.segment=Loop()}
        else {island.segment.mark(island.song.time)}
        island.scheduleLoop()
    }
    func appearanceMenu(_ menu:NSMenu){
        let root = menu.addItem(withTitle:"Nền notch",action:nil,keyEquivalent:"")
        let choices = NSMenu()
        root.submenu = choices
        func add(_ parent:NSMenu,_ key:String,_ labels:[String],_ current:Int){
            for (i,label) in labels.enumerated(){
                let item = parent.addItem(withTitle:label,action:#selector(changeScene(_:)),keyEquivalent:"")
                item.representedObject = key
                item.tag = i
                item.target = self
                item.state = current==i ? .on : .off
            }
        }
        add(choices,"MayBackground7",["Cực quang","Đêm sao băng","Bong bóng","Theo ảnh bìa","Kính nguyên bản","Hoàng hôn","Đại dương","Sakura","Thành phố mưa","Đồi cỏ"],island.styleIndex)
        choices.addItem(.separator())
        let miniStars = choices.addItem(withTitle:"Cảnh thu nhỏ ở hai cánh",action:#selector(toggleStars(_:)),keyEquivalent:"")
        miniStars.target = self
        miniStars.state = island.miniSky ? .on : .off
        let motion = NSMenu(),glass = NSMenu()
        choices.addItem(withTitle:"Chuyển động",action:nil,keyEquivalent:"").submenu = motion
        choices.addItem(withTitle:"Độ trong của kính",action:nil,keyEquivalent:"").submenu = glass
        add(motion,"MayMotion",["Tĩnh","Chậm","Vừa","Nhanh"],island.speedIndex)
        add(glass,"MayGlass7",["Trong hơn","Cân bằng","Nền đậm"],island.opacityIndex)
    }
    @objc func toggleStars(_ item:NSMenuItem){
        island.miniSky.toggle()
        UserDefaults.standard.set(!island.miniSky,forKey:"MayHideMiniStars")
        item.state = island.miniSky ? .on : .off
        island.compactSky()
        if !island.expanded {island.reshape(false)}
    }
    @objc func changeScene(_ item:NSMenuItem){
        guard let key = item.representedObject as? String else{return}
        for peer in item.menu?.items ?? [] where (peer.representedObject as? String)==key {
            peer.state = peer===item ? .on : .off
        }
        UserDefaults.standard.set(item.tag,forKey:key)
        switch key {
        case "MayMotion": island.speedIndex = item.tag
        case "MayGlass7": island.opacityIndex = item.tag
        default:island.styleIndex = item.tag
        }
        island.pending?.cancel()
        if island.expanded {island.startScene(true)}
        else {island.setOpen(true)}
        DispatchQueue.main.asyncAfter(deadline:.now()+2.6){[weak self] in
            guard let view = self?.island,!view.held,!view.inside(view.activeRect) else{return}
            view.setOpen(false)
        }
    }

    func menuWillOpen(_ menu:NSMenu) {
        if menu===pinMenu {fillPins();return}
        if menu===gameMenu {fillGames();return}
        if menu===studyMenu {fillStudy();return}
        for item in menu.items.flatMap({$0.submenu?.items ?? []}) {
            for it in [item]+(item.submenu?.items ?? []) {
                if let key=it.representedObject as? String,["MayGlass7","MayBackground7","MayMotion"].contains(key){
                    let value=key=="MayGlass7" ? island.opacityIndex : key=="MayMotion" ? island.speedIndex : island.styleIndex
                    it.state=it.tag==value ? .on:.off
                }
            }
        }
        loopItem.title=island.segment.label
        loopItem.isEnabled=island.segment.a != nil || (island.song.duration>0 && (!island.chrome || island.available))
        checkKeys()
        let s = island.song
        var state = s.title.isEmpty ? "Chưa có nhạc" : s.duration>0 ? String(format:"%.1f / %.1f giây",s.time,s.duration) : "Chưa có thời gian phát"
        if island.lyricsOn && !island.lines.isEmpty {state += " · " + String(island.lines.count) + " mốc lời"}
        if island.lyricsOn && !island.origin.isEmpty {
            state += " · " + island.origin + (island.approximate ? " (ước tính)" : "")
            if island.speechLocale != nil {state += island.ear.last == nil ? (island.recognisedCount>0 ? " · Đang đối chiếu chữ":" · Đang dò giọng") : " · Đã khớp cụm từ"}
            if island.learned != 0 && island.voiceStart==nil {state += " · Khớp CC"}
            if island.offset != 0 {state += String(format:" · %+.1f s",island.offset)}
        }
        if !island.waitingForVoice,let start = island.firstVocal {
            state += " · Câu đầu " + Song.stamp(start)
        }
        if island.timingComplete {state += " · Đã nhớ mốc video"}
        if island.song.mixedAudio {state += " · Nhiều tab đang phát"}
        if island.voiceEnabled && !island.voiceMessage.isEmpty {state += " · "+island.voiceMessage}
        menu.items.first?.title = state
    }
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:400,height:120),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let island = Island()
    lazy var keys = VolumeKeys(island.sound)
    let toggle = NSMenuItem(title:"Thay thanh âm lượng và độ sáng",action:#selector(enableKeys),keyEquivalent:"")
    @objc func enableKeys(){
        if UserDefaults.standard.bool(forKey:"volumeKeys") && keys.ready {
            keys.stop()
            UserDefaults.standard.set(false,forKey:"volumeKeys")
            toggle.state = .off
            return
        }
        UserDefaults.standard.set(true,forKey:"volumeKeys")
        keys.start()
        if !keys.ready {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            let options = ["AXTrustedCheckOptionPrompt":true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"){NSWorkspace.shared.open(url)}
            for i in 1...30 {
                DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)*2){[weak self] in self?.checkKeys()}
            }
        }
        checkKeys()
    }
    func checkKeys(){
        if UserDefaults.standard.bool(forKey:"volumeKeys"){
            let wasReady=keys.ready
            keys.start()
            if !wasReady && keys.ready && island.window != nil && !island.testing {
                island.notify("Đã nhận phím âm lượng và độ sáng")
            }
            toggle.state = !keys.ready ? .mixed : .on
            toggle.title = !keys.ready ? "Cấp Trợ năng cho âm lượng và độ sáng…" : "Thay thanh âm lượng và độ sáng"
        }
    }
    @objc func notifications(_ item:NSMenuItem){
        if item.state == .on {
            island.phone.stop()
            item.state = .off
        } else if island.phone.start(island) {item.state = .on}
        else {
            let alert = NSAlert()
            alert.messageText = "Chưa kết nối được Trung tâm thông báo"
            alert.informativeText = "Kiểm tra quyền Trợ năng của Mây và thông báo iPhone trên Mac. Tính năng thử nghiệm chỉ nhận banner có nhãn iPhone rõ ràng."
            alert.runModal()
        }
        UserDefaults.standard.set(item.state == .on,forKey:"phoneOptIn")
    }
    var preferences:NSWindow?
    weak var sideItem:NSMenuItem?
    let voiceSwitch = NSSwitch()
    let wordsSwitch = NSSwitch()
    @objc func changeWords(){
        island.wordsEnabled=wordsSwitch.state == .on
        UserDefaults.standard.set(!island.wordsEnabled,forKey:"MayWordsOff")
        island.ear=LyricEar()
        island.voiceFailed=false
        island.updateVoice()
        island.sideLyric()
    }
    @objc func changeVoice(){
        island.voiceEnabled = voiceSwitch.state == .on
        wordsSwitch.isEnabled=island.voiceEnabled
        island.ear=LyricEar()
        UserDefaults.standard.set(!island.voiceEnabled,forKey:"MayVoiceOff")
        island.voiceFailed=false
        island.voiceTried=false
        island.voiceMessage=""
        island.updateVoice()
        island.sideLyric()
    }
    let miniSwitch = NSSwitch()
    lazy var positionPicker = NSSegmentedControl(labels:["Trái","Phải"],trackingMode:.selectOne,target:self,action:#selector(saveMini))
    lazy var widthPicker = NSSegmentedControl(labels:["Gọn","Vừa","Dài"],trackingMode:.selectOne,target:self,action:#selector(saveMini))
    func reflectMini(){
        wordsSwitch.state=island.wordsEnabled ? .on:.off
        wordsSwitch.isEnabled=island.voiceEnabled
        voiceSwitch.state = island.voiceEnabled ? .on : .off
        miniSwitch.state = island.miniEnabled ? .on : .off
        sideItem?.state = miniSwitch.state
        positionPicker.selectedSegment = island.miniRight ? 1 : 0
        widthPicker.selectedSegment = island.miniWidth
        positionPicker.isEnabled = island.miniEnabled
        widthPicker.isEnabled = island.miniEnabled
    }
    @objc func showPreferences(){
        if preferences == nil {
            let w = NSWindow(contentRect:NSRect(x:0,y:0,width:396,height:603),styleMask:[.titled,.closable],backing:.buffered,defer:false)
            w.title = "Cài đặt Mây"
            w.isReleasedWhenClosed = false
            let bg = NSVisualEffectView()
            bg.material = .popover
            bg.state = .active
            w.contentView = bg
            func label(_ str:String,_ y:CGFloat,_ size:CGFloat = 13,_ bold:Bool = false){
                let field = NSTextField(labelWithString:str)
                field.font = .systemFont(ofSize:size,weight:bold ? .semibold : .regular)
                if size<13 {field.textColor = .secondaryLabelColor}
                field.sizeToFit()
                field.setFrameOrigin(NSPoint(x:22,y:y))
                bg.addSubview(field)
            }
            label("Lời nhỏ cạnh notch",185,17,true)
            label("Hiện câu đang hát khi notch thu gọn",163,12)
            miniSwitch.target = self
            miniSwitch.action = #selector(saveMini)
            miniSwitch.sizeToFit()
            miniSwitch.setFrameOrigin(NSPoint(x:374-miniSwitch.frame.width,y:180))
            miniSwitch.setAccessibilityLabel("Lời nhỏ cạnh notch")
            bg.addSubview(miniSwitch)
            let divider = NSBox(frame:NSRect(x:22,y:143,width:352,height:1))
            divider.boxType = .separator
            bg.addSubview(divider)
            for (title,y,control) in [("Vị trí",CGFloat(102),positionPicker),("Độ rộng tối đa",CGFloat(62),widthPicker)] {
                label(title,y)
                control.frame = NSRect(x:168,y:y-5,width:207,height:26)
                control.segmentDistribution = .fillEqually
                control.setAccessibilityLabel(title)
                bg.addSubview(control)
            }
            label("Chọn Gọn nếu lời che các mục trên thanh menu.",20,12)
            for v in bg.subviews {v.frame.origin.y += 90}
            let rule=NSBox(frame:NSRect(x:22,y:92,width:352,height:1))
            rule.boxType = .separator
            bg.addSubview(rule)
            label("Tự căn theo giọng hát",59,14,true)
            label("Theo dõi cả đoạn dạo và lúc hát lại khi thiếu mốc.",36,12)
            label("Chỉ Chrome hoặc Spotify · Không lưu âm thanh.",17,12)
            voiceSwitch.target=self
            voiceSwitch.action = #selector(changeVoice)
            voiceSwitch.sizeToFit()
            voiceSwitch.setFrameOrigin(NSPoint(x:374-voiceSwitch.frame.width,y:54))
            voiceSwitch.setAccessibilityLabel("Tự căn theo giọng hát")
            bg.addSubview(voiceSwitch)
            island.glassUI.settings(bg,island)
            for field in bg.subviews {field.frame.origin.y += 63}
            label("Căn lời thông minh · Apple + Whisper",36,14,true)
            label("Dùng cụm từ khớp lời khi bài hát thiếu phụ đề.",14,12)
            wordsSwitch.target=self;wordsSwitch.action=#selector(changeWords)
            wordsSwitch.sizeToFit()
            wordsSwitch.setFrameOrigin(NSPoint(x:374-wordsSwitch.frame.width,y:31))
            wordsSwitch.setAccessibilityLabel("Căn lời thông minh · Apple + Whisper")
            bg.addSubview(wordsSwitch)
            w.center()
            preferences = w
        }
        reflectMini()
        island.glassUI.theme.selectItem(at:island.styleIndex)
        NSApp.activate(ignoringOtherApps:true)
        preferences?.makeKeyAndOrderFront(nil)
    }
    @objc func saveMini(){
        island.miniEnabled = miniSwitch.state == .on
        island.miniRight = positionPicker.selectedSegment == 1
        island.miniWidth = max(0,min(2,widthPicker.selectedSegment))
        let defaults = UserDefaults.standard
        defaults.set(!island.miniEnabled,forKey:"HideSideLyric")
        defaults.set(island.miniRight,forKey:"MayMiniRight")
        defaults.set(island.miniWidth,forKey:"MayMiniWidth")
        reflectMini()
        island.sideText = ""
        island.sideLyric()
    }
    @objc func sideToggle(_ item:NSMenuItem){
        island.miniEnabled.toggle()
        UserDefaults.standard.set(!island.miniEnabled,forKey:"HideSideLyric")
        reflectMini()
        island.sideLyric()
    }
    @objc func autoSearch(_ item:NSMenuItem){
        let off = item.state == .on
        item.state = off ? .off : .on
        UserDefaults.standard.set(off,forKey:"manualOnly")
        island.lyricsOn = false
        island.updateCC()
        island.hideSide()
        island.autoLyrics()
    }
    @objc func lyricAdjust(_ sender:NSMenuItem){island.adjust(Double(sender.tag)/2)}
    @objc func retryLyrics(){
        guard !island.song.title.isEmpty,!island.ignored else{return}
        island.generation += 1
        island.pendingLyrics?.cancel()
        island.fetch?.cancel()
        island.hideSide()
        island.stopVoice()
        island.cache.removeValue(forKey:island.sheetID)
        island.lyricsOn = true
        island.lines = [];island.plain = [];island.estimated = false
        island.searchLyrics()
    }
    @objc func importLyrics(){
        let key = island.sheetID
        guard !island.song.title.isEmpty else{return}
        let picker = NSOpenPanel()
        picker.title = "Chọn lời có mốc thời gian (.lrc)"
        picker.allowsMultipleSelection = false
        picker.begin { [weak self] reply in
            guard let self,reply == .OK,self.island.sheetID == key,let url = picker.url else{return}
            guard url.pathExtension.lowercased()=="lrc",let bytes = try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize, bytes<500000,let raw = try? String(contentsOf:url,encoding:.utf8) else{NSSound.beep();return}
            var timing=[Double:[WordStamp]]()
            let l = parseLRC(raw,&timing).filter{$0.0.isFinite && $0.0>=0}
            guard !l.isEmpty else{NSSound.beep();return}
            self.island.generation += 1
            self.island.pendingLyrics?.cancel()
            self.island.fetch?.cancel()
            self.island.lyricsOn = true
            self.island.applySheet(.init(timed:l,words:l.map{$0.1},source:"LRC cá nhân",timing:timing))
            self.island.adjust(0)
        }
    }
    @objc func youtube(){island.choose(true)}
    @objc func spotify(){island.choose(false)}

    func applicationDidFinishLaunching(_ note:Notification) {
        panel.acceptsMouseMovedEvents = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        let root = FlippedRoot()
        root.wantsLayer = true
        panel.contentView = root
        root.addSubview(island)
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle:"Đồng bộ",action:nil,keyEquivalent:"")
        menu.addItem(.separator())
        let settings = menu.addItem(withTitle:"Cài đặt Mây…",action:#selector(showPreferences),keyEquivalent:",")
        settings.target = self
        settings.image = NSImage(systemSymbolName:"gearshape",accessibilityDescription:nil)
        loopItem.target=self
        loopItem.action=#selector(markLoop)
        menu.addItem(loopItem)
        appearanceMenu(menu)
        menu.addItem(.separator())
        menu.addItem(withTitle:"YouTube · Chrome",action:#selector(youtube),keyEquivalent:"").target = self
        menu.addItem(withTitle:"Spotify",action:#selector(spotify),keyEquivalent:"").target = self
        menu.addItem(.separator())
        let side = menu.addItem(withTitle:"Lời nhỏ cạnh notch",action:#selector(sideToggle(_:)),keyEquivalent:"")
        sideItem = side
        side.target = self
        side.state = island.miniEnabled ? .on : .off
        let auto = menu.addItem(withTitle:"Tự tìm lời từ nhiều nguồn",action:#selector(autoSearch(_:)),keyEquivalent:"")
        auto.target = self
        auto.state = UserDefaults.standard.bool(forKey:"manualOnly") ? .off : .on
        let row = menu.addItem(withTitle:"Căn lời bài hát",action:nil,keyEquivalent:"")
        let sub = NSMenu()
        row.submenu = sub
        for (title,tag) in [("Lời sớm hơn 0,5 giây",1),("Lời muộn hơn 0,5 giây",-1),("Đặt lại thời gian",0)] {
            let item = sub.addItem(withTitle:title,action:#selector(lyricAdjust(_:)),keyEquivalent:"")
            item.tag = tag
            item.target = self
        }
        sub.addItem(withTitle:"Chọn tệp LRC…",action:#selector(importLyrics),keyEquivalent:"").target = self
        sub.addItem(withTitle:"Tìm lại lời",action:#selector(retryLyrics),keyEquivalent:"").target = self
        extras(menu)
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(withTitle:"Thoát Mây",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"")
        island.menu = menu
        NotificationCenter.default.addObserver(forName:.NSProcessInfoPowerStateDidChange,object:nil,queue:.main){[weak self] _ in self?.island.compactSky()}
        NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil,queue:.main){[weak self] _ in
            guard let view = self?.island else{return}
            view.sideText = ""
            view.sideLyric()
            view.startScene(view.expanded)
            view.animate()
        }
        let phone = menu.insertItem(withTitle:"Thông báo iPhone qua Trợ năng (thử nghiệm)",action:#selector(notifications(_:)),keyEquivalent:"",at:menu.items.count-1)
        phone.target = self
        layout()
        island.sound.changed = { [weak self] in self?.island.volumeHUD($0) }
        keys.showLight = { [weak self] in self?.island.volumeHUD($0,light:true) }
        island.sound.start()
        if !island.testing {
            UserDefaults.standard.register(defaults:["volumeKeys":true])
            checkKeys()
            if CommandLine.arguments.contains("--health6"){
                print("Mây 8.0 · AX",AXIsProcessTrusted(),"keys",keys.ready,"display",Backlight.current() != nil)
                fflush(stdout)
                DispatchQueue.main.asyncAfter(deadline:.now()+6){[weak self] in
                    guard let v=self?.island else{return}
                    print("source",v.chrome ? "Chrome":"Spotify","clock",v.song.duration>0,"playing",v.song.playing,"lyrics",v.lines.count,"helper",v.voiceTask != nil)
                    fflush(stdout)
                }
            }
            if UserDefaults.standard.bool(forKey:"volumeKeys") && !keys.ready {
                _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
            }
            Timer.scheduledTimer(withTimeInterval:3,repeats:true){ [weak self] _ in self?.checkKeys() }.tolerance = 0.6
            beginExtras();startAgenda()
            if keys.tap==nil && UserDefaults.standard.bool(forKey:"volumeKeys") {
                island.notify("Phím hệ thống · Kiểm tra Trợ năng")
            }
            island.monitor()
            if UserDefaults.standard.bool(forKey:"phoneOptIn") && island.phone.start(island){phone.state = .on}
            let events = NSWorkspace.shared.notificationCenter
            for name in [NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.screensDidSleepNotification] {
                events.addObserver(forName:name,object:nil,queue:.main){[weak self] _ in
                    self?.island.sideSleeping = true
                    self?.island.setOpen(false)
                    self?.island.closeShelf();self?.island.toast?.orderOut(nil)
                    self?.island.stopVoice()
                    self?.island.hideSide()
                    self?.island.phone.clear()
                }
            }
            for name in [NSWorkspace.sessionDidBecomeActiveNotification,NSWorkspace.screensDidWakeNotification] {
                events.addObserver(forName:name,object:nil,queue:.main){[weak self] _ in
                    self?.island.sideSleeping = false
                    self?.island.sync()
                }
            }
        }
        if island.testing {
            precondition(parseLRC("[00:01.20]A\n[00:02.00]B").count == 2)
            let fixture = NSAppleEventDescriptor.list()
            for value in ["https://music.youtube.com/watch?v=abcdefghijk&list=abc","Test - YouTube","{\"playing\":true,\"position\":9,\"duration\":180,\"title\":\"Test\"}","100"] {
                fixture.insert(NSAppleEventDescriptor(string:value),at:0)
            }
            let probe = chromeSong(fixture)
            precondition(probe.0.playing && probe.0.position == 9 && probe.2 == 100 && probe.0.url.hasSuffix("abcdefghijk/mqdefault.jpg"))
            var err:NSDictionary?
            precondition(NSAppleScript(source:chromeScript)!.compileAndReturnError(&err))
            _ = chromeAudible()
            island.phone.view = island
            island.showPhone(true)
            precondition(island.phoneIcon.opacity == 1)
            island.phone.clear()
            precondition(island.phoneIcon.opacity == 0 && island.previewText.isEmpty)
            if let data = try? Data(contentsOf:URL(fileURLWithPath:"work/anh.json")),let rows = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
                for name in ["YouTube · Chrome","Duniverse"] {
                    let s = Song(title:"ANH BÌNH THƯỜNG - DUNIVERSE | Official Music Video (‘Người Tiên Phonk | 3 Từ’ EP)",artist:name,duration:204)
                    let k = MatchKey(s,yt:true)
                    let l = parseLRC(rows[0]["syncedLyrics"] as? String ?? "")
                    print(k.track,k.artist,k.score(rows[0],s),l.count)
                    fflush(stdout)
                    precondition(k.auto && k.track=="ANH BÌNH THƯỜNG" && k.artist=="DUNIVERSE" && k.score(rows[0],s)>0)
                    island.lines = l
                    island.lyricsOn = true
                    for pos in [0.0,15,21,18,14,25] {
                        island.song.position = pos
                        island.refresh()
                        let line = l.last(where:{$0.0<=pos})?.1 ?? ""
                        precondition(island.lyric.string as? String == (line.isEmpty ? "♪" : line))
                    }
                    island.lines = []
                    island.lyricsOn = false
                }
            }
            if let data = try? Data(contentsOf:URL(fileURLWithPath:"work/nct.html")) {
                let words = Island.nctWords(data)
                let sheet = Island.estimate(words,duration:244.261,intro:11)
                print("NCT",words.count,sheet.count)
                fflush(stdout)
                precondition(words.count>40 && sheet.first?.0==11 && sheet.last!.0<244)
                for i in 1..<sheet.count {precondition(sheet[i].0>sheet[i-1].0)}
                let pinned = Island.retime(sheet,["8":45.5,"20":107.2],244.261)
                precondition(pinned[8].0==45.5 && pinned[20].0==107.2 && pinned[12].0>45.5 && pinned[12].0<107.2)
                island.chrome = true
                island.song = Song(title:"VŨ THUỲ LINH – TRỘM VÍA | OFFICIAL MUSIC VIDEO | Em Là Cô Dâu Việt Nam",artist:"Vũ Thuỳ Linh Official",url:"https://i.ytimg.com/vi/S-YVjeYC4T8/mqdefault.jpg",position:87,duration:244.261)
                island.lyricsOn = true
                island.searchLyrics()
            }
            if let data = try? Data(contentsOf:URL(fileURLWithPath:"work/playah.json")),let rows = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
                let mv = Song(title:"SOOBIN X SLIMV - THE PLAYAH (Special Performance / Official Music Video)",artist:"SOOBIN Official",url:"https://i.ytimg.com/vi/d44UTUSTYKU/mqdefault.jpg",duration:506.701)
                let k = MatchKey(mv,yt:true)
                let best = rows.max{k.score($0,mv)<k.score($1,mv)}!
                let l = LyricClock.align(parseLRC(best["syncedLyrics"] as? String ?? ""),song:mv)
                print("MV",best["id"]!,l.count,l[30].0,l[42].0)
                fflush(stdout)
                precondition(k.auto && l.count==97 && abs(l[30].0-147.9)<0.6 && abs(l[42].0-188.7)<0.6)
                let cues = (0..<5).map{["t":$0*3,"end":$0*3+2,"line":"test"] as [String:Any]}
                let json = String(data:try! JSONSerialization.data(withJSONObject:cues),encoding:.utf8)!
                let matches = LyricClock.captionSheet(json,duration:20)
                precondition(matches.count==6 && matches[2].0==6)
                island.generation += 1
                island.fetch?.cancel()
                island.song = mv
                island.lyricsOn = true
                island.searchLyrics()
            }

            var trial = Island.CaptionFit()
            let demo = [(10.0,"Câu kiểm thử thứ nhất"),(14.0,"Đây là câu tiếp theo"),(18.0,"Đoạn kiểm thử cuối cùng")]
            trial.prepare(demo)
            trial.observe(demo[0].1,at:16,lines:demo)
            precondition(trial.shift==nil)
            trial.observe(demo[1].1,at:20.2,lines:demo)
            trial.observe(demo[2].1,at:50,lines:demo)
            precondition(abs((trial.shift ?? 0)-6.1)<0.01)
            print("caption clock test passed")
            if let data = try? Data(contentsOf:URL(fileURLWithPath:"work/perfect.json")),let rows = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
                let s = Song(title:"Shiki - Perfect (ft. Tyronee) ['Lặng' EP]",artist:"YouTube · Chrome",duration:188)
                let k = MatchKey(s,yt:true)
                let best = rows.max{k.score($0,s)<k.score($1,s)}!
                let l = parseLRC(best["syncedLyrics"] as? String ?? "")
                print(k.track,k.artist,k.auto,best["artistName"]!,l.count,l.first?.0 ?? -1)
                fflush(stdout)
                precondition(k.auto && k.track=="Perfect" && k.artist=="Shiki" && k.score(best,s)>0 && l.count>50)
                for pos in [0.0,26,45,126,28,180] {
                    let i = l.lastIndex{$0.0<=pos} ?? -1
                    precondition(i<0 || l[i].0<=pos)
                    precondition(i+1==l.count || l[i+1].0>pos)
                }
            }
            if let data = try? Data(contentsOf:URL(fileURLWithPath:"work/lrctest.json")),
               let rows = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
                let s = Song(title:"Coldplay - Yellow (Official Video)",artist:"Coldplay",duration:269)
                let k = MatchKey(s,yt:true)
                let best = rows.max{ k.score($0,s) < k.score($1,s) }!
                let timed = parseLRC(best["syncedLyrics"] as? String ?? "")
                print("live fixture",k.score(best,s),timed.count)
                precondition(k.score(best,s)>0 && timed.count>0)
            }
            print("Backlight read",Backlight.current() != nil,"write symbol",Backlight.set != nil,"AX",AXIsProcessTrusted())
            let mv = Song(title:"Mai - Đường về (Official MV)",artist:"Mai",duration:205)
            let key = MatchKey(mv,yt:true)
            precondition(key.auto && key.track=="Đường về" && key.artist=="Mai")
            for title in ["Podcast Official MV","Vlog 02","Hướng dẫn làm bánh","Review phim","Bài giảng số 5"] {precondition(MatchKey(Song(title:title),yt:true).skip)}
            let unknown = MatchKey(Song(title:"Chuyện ngày hôm qua"),yt:true)
            precondition(!unknown.skip && !unknown.auto)
            precondition(MatchKey(probe.0,yt:true).auto)
            precondition(MatchKey(Song(title:"Test"),yt:false).auto)
            for (n,d,ok) in [("Duong ve",206.0,true),("Đường về remix",205,false),("Đường về",298,false),("Về nhà",205,false)] {
                precondition((key.score(["trackName":n,"artistName":"Mai","duration":d,"plainLyrics":"demo"],mv)>0)==ok)
            }
            print("classification, version, duration and title checks passed")
            if island.song.title.isEmpty {island.song = Song(title:"Bên khung cửa sổ",artist:"Mây • Piano",playing:true,position:60,duration:180)}
            island.updateSong()
            island.reshape(false)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.48){
                let view = self.island
                let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"work/mini.png"))
            }
            for (i,light) in [false,true].enumerated(){
                DispatchQueue.main.asyncAfter(deadline:.now()+3.9+Double(i)*0.7){ self.island.volumeHUD(0.65,light:light) }
                DispatchQueue.main.asyncAfter(deadline:.now()+4.35+Double(i)*0.7){
                    let view = self.panel.contentView!
                    let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                    view.cacheDisplay(in:view.bounds,to:rep)
                    try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"work/hud\(i).png"))
                }
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+2.3){
                let view = self.island
                let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"work/preview.png"))
            }
            print("screen",panel.frame,"battery",battery())
            fflush(stdout)
            for i in 1...6 {
                DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)*0.6){ self.island.setOpen(i%2 == 1) }
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+8){print("network",self.island.origin,self.island.lines.count,self.island.estimated);precondition(!self.island.hudVisible); NSApp.terminate(nil)}
        }
    }
    func applicationWillTerminate(_ notification:Notification){island.stopVoice()}
    func layout() {
        guard let screen = NSScreen.screens.first(where:{$0.safeAreaInsets.top > 0}) ?? NSScreen.main else {return}
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        island.setup(screen)
        CATransaction.commit()
        panel.orderFrontRegardless()
    }
    func applicationDidChangeScreenParameters(_ notification:Notification){layout()}
}
let application = NSApplication.shared
signal(SIGPIPE,SIG_IGN)
let delegate = App()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
