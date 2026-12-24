import EventKit

struct Assignment:Codable {
    var id=UUID().uuidString
    var title:String, due:Date, starred=false
    var eventID:String?, external:String?, calendarID:String?, baseline:Date?
    mutating func link(_ e:EKEvent){
        eventID=e.eventIdentifier;external=e.calendarItemExternalIdentifier
        calendarID=e.calendar.calendarIdentifier;baseline=e.startDate;due=e.startDate
    }
    mutating func unlink(){eventID=nil;external=nil;calendarID=nil;baseline=nil}
    enum Change {case same,local,remote,conflict}
    func change(_ remote:Date)->Change{
        guard let baseline else{return .same}
        if abs(due.timeIntervalSince(remote))<1{return .same}
        if abs(due.timeIntervalSince(baseline))<1{return .remote}
        return abs(remote.timeIntervalSince(baseline))<1 ? .local:.conflict
    }
    func shouldRemind(at now:Date,game:Bool)->Bool{
        let seconds=due.timeIntervalSince(now)
        return seconds>0 && (starred && seconds<=86400 || (game ? seconds<3600 : seconds<=5400))
    }
    var label:String{(starred ? "★ " : "")+title+" · "+DateFormatter.localizedString(from:due,dateStyle:.short,timeStyle:.short)}
}
final class Agenda {
    var store:EKEventStore?
    var tasks:[Assignment]=(prefs.data(forKey:"assignments").flatMap{try? JSONDecoder().decode([Assignment].self,from:$0)}) ?? []
    var events=[EKEvent](),status=[String:String](),sent=[String:Date]()
    var connected:Bool{prefs.bool(forKey:"calendarConnected") && EKEventStore.authorizationStatus(for:.event) == .fullAccess}
    func save(){if let data=try? JSONEncoder().encode(tasks){prefs.set(data,forKey:"assignments")}}
    func match(_ task:Assignment)->EKEvent?{
        guard connected,let id=task.eventID,let store else{return nil}
        if let event=store.event(withIdentifier:id),event.calendar.calendarIdentifier==task.calendarID{return event}
        guard let key=task.external,!key.isEmpty else{return nil}
        let choices=store.calendarItems(withExternalIdentifier:key).compactMap{$0 as? EKEvent}.filter{$0.calendar.calendarIdentifier==task.calendarID && !$0.hasRecurrenceRules}
        return choices.count==1 ? choices[0]:nil
    }
    func reconcile(_ i:Int,preferLocal:Bool=false){
        var task=tasks[i]
        guard task.eventID != nil else{return}
        guard connected,let store else{status[task.id]="Chờ kết nối Lịch";return}
        guard let event=match(task) else{status[task.id]="Cần kiểm tra liên kết";return}
        guard !event.hasRecurrenceRules,!event.isAllDay else{status[task.id]="Cần kiểm tra liên kết";return}
        switch task.change(event.startDate) {
        case .conflict where !preferLocal:status[task.id]="Chọn hạn muốn giữ";return
        case .local,.conflict:
            guard event.calendar.allowsContentModifications else{status[task.id]="Lịch chỉ đọc";return}
            let duration=event.endDate.timeIntervalSince(event.startDate)
            event.startDate=task.due;event.endDate=task.due.addingTimeInterval(max(60,duration))
            do {try store.save(event,span:.thisEvent)} catch {
                event.rollback();status[task.id]="Chờ đồng bộ";return
            }
        case .remote,.same:break
        }
        task.link(event);tasks[i]=task;status[task.id]=nil
    }
    func pull(){
        events=[]
        if connected {
            if store==nil {store=EKEventStore()}
            if let store {
                let now=Date()
                events=store.events(matching:store.predicateForEvents(withStart:now, end:now.addingTimeInterval(7*86400),calendars:nil)).filter{!$0.isAllDay && $0.startDate>now && $0.status != .canceled}.sorted{$0.startDate<$1.startDate}
            }
        } else {store=nil}
        let before=tasks.map{($0.due,$0.eventID)}
        for i in tasks.indices {reconcile(i)}
        if tasks.indices.contains(where:{tasks[$0].due != before[$0].0 || tasks[$0].eventID != before[$0].1}){save()}
    }
    var upcoming:[EKEvent]{
        let linked=Set(tasks.compactMap{$0.eventID})
        return events.filter{ !linked.contains($0.eventIdentifier ?? "") }
    }
    func remind(_ view:Island){
        guard enabled("remind"),!view.sideSleeping,!view.dragActive,!view.hudVisible,view.toast==nil else{return}
        let now=Date()
        sent=sent.filter{$0.value>now}
        var list=tasks
        if !view.gaming {
            list += upcoming.map{Assignment(id:$0.eventIdentifier ?? $0.calendarItemIdentifier,title:$0.title ?? "Lịch học",due:$0.startDate)}
        }
        for job in list.sorted(by:{$0.due<$1.due}) where job.shouldRemind(at:now,game:view.gaming) && sent[job.id] != job.due {
            view.notify("⏱  "+job.label,critical:true)
            sent[job.id]=job.due;break
        }
    }
}
extension App {
    func startAgenda(){
        agenda.pull()
        NotificationCenter.default.addObserver(forName:.EKEventStoreChanged,object:nil,queue:.main){[weak self] _ in
            guard let self,self.agenda.connected else{return}
            self.reloadCalendar?.cancel()
            let task=DispatchWorkItem{[weak self] in self?.agenda.pull()}
            self.reloadCalendar=task;DispatchQueue.main.asyncAfter(deadline:.now()+1,execute:task)
        }
        Timer.scheduledTimer(withTimeInterval:30,repeats:true){[weak self] _ in
            guard let self else{return}
            if self.agenda.connected && Date().timeIntervalSince(self.lastAgenda)>300 {self.agenda.pull();self.lastAgenda=Date()}
            self.agenda.remind(self.island)
        }.tolerance=3
    }
    @objc func connectCalendar(){
        if prefs.bool(forKey:"calendarConnected"){
            prefs.set(false,forKey:"calendarConnected");agenda.pull();return
        }
        let store=EKEventStore()
        store.requestFullAccessToEvents{[weak self] ok,_ in DispatchQueue.main.async {
            prefs.set(ok,forKey:"calendarConnected")
            if ok {self?.agenda.store=store;self?.agenda.pull()}
            self?.island.notify(ok ? "Đã kết nối Lịch":"Chưa có quyền Lịch",critical:true)
        }}
    }
    func taskIndex(_ it:NSMenuItem)->Int?{agenda.tasks.firstIndex{$0.id==it.representedObject as? String}}
    func fillStudy(){
        let m=studyMenu;m.removeAllItems()
        item(m,"Thêm bài tập…",#selector(editTask))
        item(m,prefs.bool(forKey:"calendarConnected") ? "Ngắt kết nối Lịch":"Kết nối Lịch trên Mac…",#selector(connectCalendar))
        if agenda.connected {agenda.pull()}
        for task in agenda.tasks.sorted(by:{$0.due<$1.due}){
            let state=agenda.status[task.id] ?? (task.eventID==nil ? "" : "Đã liên kết")
            let sub=child(m,task.label+(state.isEmpty ? "" : " · "+state))
            item(sub,"Đổi hạn…",#selector(editTask),task.id)
            item(sub,task.starred ? "Bỏ quan trọng":"Đánh dấu quan trọng",#selector(starTask),task.id)
            if task.eventID != nil {
                if let event=agenda.match(task),task.change(event.startDate) == .conflict {
                    item(sub,"Giữ hạn trên Mac",#selector(useLocal),task.id)
                    item(sub,"Dùng hạn trên Lịch · "+DateFormatter.localizedString(from:event.startDate,dateStyle:.short,timeStyle:.short),#selector(useRemote),task.id)
                }
                item(sub,"Giữ bài tập và bỏ liên kết",#selector(unlinkTask),task.id)
                if agenda.status[task.id]=="Cần kiểm tra liên kết" {item(sub,"Kiểm tra sự kiện đã mất…",#selector(deleteTask),task.id)}
            } else if let store=agenda.store,agenda.connected {
                let calendars=child(sub,"Thêm vào lịch")
                for c in store.calendars(for:.event) where c.allowsContentModifications {
                    item(calendars,c.source.title+" · "+c.title,#selector(linkTask),[task.id,c.calendarIdentifier])
                }
                for event in agenda.upcoming where event.title==task.title && abs(event.startDate.timeIntervalSince(task.due))<60 && !event.hasRecurrenceRules && event.calendar.allowsContentModifications {
                    item(sub,"Liên kết sự kiện có sẵn · "+event.calendar.title,#selector(linkTask),[task.id,event.eventIdentifier!,"existing"])
                }
            }
            item(sub,"Xóa trên Mac…",#selector(deleteTask),task.id)
        }
        if agenda.connected {
            m.addItem(.separator())
            for event in agenda.upcoming.prefix(12){
                let text=Assignment(title:event.title ?? "Lịch học",due:event.startDate).label
                m.addItem(withTitle:text,action:nil,keyEquivalent:"")
            }
        }
    }
    @objc func editTask(_ it:NSMenuItem){
        let idx=taskIndex(it)
        var job=idx.map{agenda.tasks[$0]} ?? Assignment(title:"",due:Date().addingTimeInterval(7200))
        let alert=NSAlert();alert.messageText=idx==nil ? "Thêm bài tập":"Đổi hạn nộp"
        let name=NSTextField(string:job.title);name.placeholderString="Tên bài tập";name.isEditable=idx==nil
        let picker=NSDatePicker()
        picker.datePickerElements=[.yearMonthDay,.hourMinute];picker.dateValue=job.due
        let stack=NSStackView(views:[name,picker]);stack.orientation = .vertical;stack.alignment = .leading
        name.widthAnchor.constraint(equalToConstant:300).isActive=true
        stack.frame=NSRect(x:0,y:0,width:300,height:68)
        alert.accessoryView=stack;alert.addButton(withTitle:"Lưu");alert.addButton(withTitle:"Hủy")
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        job.title=name.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !job.title.isEmpty else{NSSound.beep();return}
        job.due=picker.dateValue
        if let idx {agenda.tasks[idx].due=job.due;agenda.reconcile(idx)}
        else {agenda.tasks.append(job)}
        agenda.save()
    }
    @objc func starTask(_ it:NSMenuItem){if let i=taskIndex(it){agenda.tasks[i].starred.toggle();agenda.save()}}
    @objc func unlinkTask(_ it:NSMenuItem){if let i=taskIndex(it){agenda.tasks[i].unlink();agenda.status[agenda.tasks[i].id]=nil;agenda.save()}}
    @objc func useLocal(_ it:NSMenuItem){if let i=taskIndex(it){agenda.reconcile(i,preferLocal:true);agenda.save()}}
    @objc func useRemote(_ it:NSMenuItem){if let i=taskIndex(it),let event=agenda.match(agenda.tasks[i]){agenda.tasks[i].link(event);agenda.status[agenda.tasks[i].id]=nil;agenda.save()}}
    @objc func deleteTask(_ it:NSMenuItem){
        guard let i=taskIndex(it) else{return}
        let a=NSAlert();a.messageText="Giữ bài tập trên Mac?"
        a.informativeText=agenda.tasks[i].title+" · Thao tác này chỉ áp dụng cho bản lưu trong Mây."
        a.addButton(withTitle:"Giữ bài tập");a.addButton(withTitle:"Xóa trên Mac")
        NSApp.activate(ignoringOtherApps:true)
        if a.runModal() == .alertSecondButtonReturn {agenda.tasks.remove(at:i);agenda.save()}
    }
    @objc func linkTask(_ it:NSMenuItem){
        guard let args=it.representedObject as? [String],let i=agenda.tasks.firstIndex(where:{$0.id==args[0]}),agenda.tasks[i].eventID==nil,agenda.connected,let store=agenda.store else{return}
        let job=agenda.tasks[i]
        if args.count==3 {
            guard let e=store.event(withIdentifier:args[1]),e.title==job.title,abs(e.startDate.timeIntervalSince(job.due))<60,!e.hasRecurrenceRules else{return}
            agenda.tasks[i].link(e)
        } else {
            guard let c=store.calendar(withIdentifier:args[1]),c.allowsContentModifications else{return}
            let event=EKEvent(eventStore:store);event.title=job.title;event.calendar=c
            event.startDate=job.due;event.endDate=job.due.addingTimeInterval(900)
            do {try store.save(event,span:.thisEvent);agenda.tasks[i].link(event)}
            catch {island.notify("Chưa thêm được vào lịch",critical:true);return}
        }
        agenda.save();agenda.pull()
    }
}
