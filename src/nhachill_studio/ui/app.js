(function () {
  "use strict";

  var fallbackTools = [
    { code:"lighting_layout",name:"Bố trí chiếu sáng",description:"Tạo phương án ánh sáng từ mặt bằng hoặc bản render.",group:"plan",tone:"teal",icon:"☼",credit:10,art:"AI\nMặt bằng\nchiếu sáng",slot:"custom",input:{allows_style:true,uses_room_type:false} },
    { code:"sketch_to_render",name:"Phác thảo - Render",description:"Chuyển phác thảo kiến trúc thành hình render chân thực.",group:"render",tone:"sky",icon:"✎",credit:20,art:"AI\nRender ảnh\ntừ phác thảo",slot:"3d",input:{allows_style:true,uses_room_type:true} },
    { code:"tool_region_edit",name:"Sửa vùng chọn",description:"Chọn một khu vực và yêu cầu AI thay đổi đúng vùng đó.",group:"render",tone:"mint",icon:"⌖",credit:0,art:"AI\nSửa vùng chọn",slot:"2d",input:{allows_style:false,uses_room_type:false} },
    { code:"tool_360",name:"Toàn cảnh 360",description:"Biến ảnh render hoàn chỉnh thành panorama 360 độ.",group:"presentation",tone:"sky",icon:"◎",credit:20,art:"AI\nToàn cảnh\n360",slot:"3d",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_floorplan",name:"Ảnh → Mặt bằng",description:"Chuyển phối cảnh thành bản vẽ mặt bằng nhìn từ trên xuống.",group:"plan",tone:"amber",icon:"▦",credit:10,art:"AI\nMặt bằng\n2D",slot:"floor_plan",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_annotate",name:"Sơ đồ chú thích",description:"Tạo sơ đồ vật liệu và chi tiết từ bản render.",group:"presentation",tone:"coral",icon:"≡",credit:10,art:"AI\nChú thích\nthiết kế",slot:"annotate",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_moodboard",name:"Tạo Moodboard",description:"Tạo bảng cảm hứng vật liệu và phong cách chuyên nghiệp.",group:"concept",tone:"rose",icon:"◫",credit:10,art:"AI\nMoodboard",slot:"moodboard",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_cutaway",name:"Mặt bằng → 3D",description:"Phát triển mặt bằng thành hình khối và không gian 3D.",group:"plan",tone:"mint",icon:"⌂",credit:20,art:"AI\nMặt bằng\n3D",slot:"custom",input:{allows_style:true,uses_room_type:true} },
    { code:"tool_multi_view",name:"Thêm góc nhìn",description:"Tạo nhiều góc nhìn đồng nhất từ một thiết kế.",group:"presentation",tone:"teal",icon:"⊞",credit:20,art:"AI\nMulti View",slot:"custom",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_material_concept",name:"Ý tưởng vật liệu",description:"Khám phá tổ hợp vật liệu phù hợp với không gian.",group:"concept",tone:"amber",icon:"◇",credit:10,art:"AI\nMaterial\nConcept",slot:"custom",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_detail_board",name:"Board chi tiết",description:"Tạo bảng chi tiết phục vụ triển khai nội thất.",group:"presentation",tone:"coral",icon:"▤",credit:20,art:"AI\nDetail Board",slot:"custom",input:{allows_style:true,uses_room_type:false} },
    { code:"tool_concept_board",name:"Concept Board",description:"Tổng hợp ý tưởng, bảng màu và vật liệu cho dự án.",group:"concept",tone:"rose",icon:"▧",credit:10,art:"AI\nConcept Board",slot:"custom",input:{allows_style:true,uses_room_type:false} }
  ];
  var tones=["rose","sky","amber","mint","coral","teal"];
  var state={query:"",filter:"all",modalTool:null,toastTimer:null,connected:false,email:"",captured:false,resultUrl:"",tools:fallbackTools.slice(),presets:[],rooms:[],quota:null,selectedCode:"sketch_to_render",busy:false};

  function $(id){return document.getElementById(id);}
  function bridge(name){return window.sketchup&&typeof window.sketchup[name]==="function";}
  function call(name,value){
    if(!bridge(name)){toast("Cầu nối SketchUp chưa sẵn sàng: "+name,true);return false;}
    if(typeof value==="undefined")window.sketchup[name]();else window.sketchup[name](value);
    return true;
  }
  function escapeHtml(value){return String(value).replace(/[&<>"']/g,function(c){return{"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#039;"}[c];});}
  function normalize(value){return String(value||"").toLocaleLowerCase("vi").normalize("NFD").replace(/[\u0300-\u036f]/g,"");}
  function toast(message,error){var el=$("toast");el.textContent=message;el.className="toast show"+(error?" error":"");clearTimeout(state.toastTimer);state.toastTimer=setTimeout(function(){el.className="toast";},3400);}
  function setModal(id,show){var el=$(id);el.classList.toggle("show",show);el.setAttribute("aria-hidden",show?"false":"true");}
  function toolByCode(code){return state.tools.find(function(t){return t.code===code;})||fallbackTools.find(function(t){return t.code===code;});}
  function visibleTools(){var q=normalize(state.query);return state.tools.filter(function(t){var group=state.filter==="all"||t.group===state.filter;return group&&(!q||normalize(t.name+" "+t.description+" "+t.code).indexOf(q)!==-1);});}
  function card(tool){
    var price=tool.credit===0?"Miễn phí":tool.credit+" credit";
    return '<article class="tool-card'+(tool.code===state.selectedCode?' selected':'')+'" data-tone="'+escapeHtml(tool.tone)+'"><div class="tool-media" data-art="'+escapeHtml(tool.art)+'"><span class="tool-art-icon">'+escapeHtml(tool.icon)+'</span><span class="tool-price">◉ '+escapeHtml(price)+'</span><button class="tool-info" data-info="'+escapeHtml(tool.code)+'">?</button></div><div class="tool-caption"><span class="tool-small-icon">'+escapeHtml(tool.icon)+'</span><div class="tool-copy"><button class="tool-title" data-select="'+escapeHtml(tool.code)+'">'+escapeHtml(tool.name)+'</button><p class="tool-description">'+escapeHtml(tool.description)+'</p></div></div></article>';
  }
  function renderTools(){
    var rows=visibleTools();$("toolsGrid").innerHTML=rows.map(card).join("");$("toolCount").textContent=String(rows.length);$("emptyState").hidden=rows.length>0;
    document.querySelectorAll("[data-select]").forEach(function(b){b.onclick=function(){selectTool(b.dataset.select);};});
    document.querySelectorAll("[data-info]").forEach(function(b){b.onclick=function(e){e.stopPropagation();showInfo(b.dataset.info);};});
  }
  function selectTool(code){
    var tool=toolByCode(code);if(!tool)return;state.selectedCode=code;$("workflowSelect").value=code;syncCapabilities();renderTools();updateRenderButton();toast("Đã chọn "+tool.name+". Chụp góc nhìn rồi Render.");document.querySelector(".native-workbench").scrollIntoView({behavior:"smooth",block:"start"});
  }
  function showInfo(code){var t=toolByCode(code);if(!t)return;state.modalTool=t;$("modalTitle").textContent=t.name;$("modalIcon").textContent=t.icon;$("modalDescription").textContent=t.description+" Chọn công cụ này để dùng trực tiếp với góc nhìn SketchUp.";$("modalOpen").textContent="Chọn công cụ →";setModal("toolModal",true);}
  function closeToolModal(){setModal("toolModal",false);state.modalTool=null;}
  function mergeCatalog(rows){
    if(!Array.isArray(rows)||!rows.length)return;
    state.tools=rows.filter(function(w){return w.allowed!==false&&w.viewer_type!=="model3d";}).map(function(w,i){
      var fallback=fallbackTools.find(function(f){return f.code===w.code;})||{};
      return{code:w.code,name:(w.label_i18n&&w.label_i18n.vi)||w.label||w.code,description:(w.description_i18n&&w.description_i18n.vi)||w.description||"Công cụ Nhachill AI.",group:fallback.group||"render",tone:fallback.tone||tones[i%tones.length],icon:fallback.icon||"✦",credit:Number(w.credit_cost||0),art:fallback.art||("AI\n"+((w.label_i18n&&w.label_i18n.vi)||w.label||"Nhachill")),slot:w.slot||"2d",input:w.input||{},quality_tiers:w.quality_tiers||[]};
    });
    if(!toolByCode(state.selectedCode)&&state.tools[0])state.selectedCode=state.tools[0].code;
  }
  function populateControls(){
    $("workflowSelect").innerHTML=state.tools.map(function(t){return'<option value="'+escapeHtml(t.code)+'">'+escapeHtml(t.name)+'</option>';}).join("");$("workflowSelect").value=state.selectedCode;
    $("presetSelect").innerHTML='<option value="">Không áp dụng phong cách</option>'+state.presets.map(function(p){return'<option value="'+escapeHtml(p.id)+'">'+escapeHtml(p.name)+'</option>';}).join("");
    $("roomSelect").innerHTML='<option value="">Tự động</option>'+state.rooms.filter(function(r){return r.active!==false;}).map(function(r){return'<option value="'+escapeHtml(r.code)+'">'+escapeHtml(r.name)+'</option>';}).join("");
    var q=state.quota;if(q){var remaining=q.remaining!=null?q.remaining:(q.remaining_credits!=null?q.remaining_credits:(q.available_credits!=null?q.available_credits:"—"));var total=Number(q.quota_limit||q.total_credits||0)+Number(q.bonus_credits||0);$("quotaText").textContent="Credits: "+remaining+(total?" / "+total:"");}
    syncCapabilities();renderTools();updateRenderButton();
  }
  function syncCapabilities(){var t=toolByCode(state.selectedCode);var canStyle=!t||!t.input||t.input.allows_style!==false;var usesRoom=!!(t&&t.input&&t.input.uses_room_type);$("presetSelect").disabled=!canStyle;$("roomSelect").disabled=!usesRoom;$("roomSelect").parentElement.style.opacity=usesRoom?"1":".48";var tiers=t&&Array.isArray(t.quality_tiers)?t.quality_tiers:[];$("qualitySelect").innerHTML='<option value="">Mặc định</option>'+tiers.map(function(x){var value=typeof x==="string"?x:(x.code||x.value||"");var label=typeof x==="string"?x:(x.label||x.name||value);return'<option value="'+escapeHtml(value)+'">'+escapeHtml(label)+'</option>';}).join("");}
  function updateRenderButton(){$("renderButton").disabled=!(state.connected&&state.captured&&state.selectedCode&&!state.busy);}
  function setBusy(busy,label){state.busy=busy;$("renderStatus").textContent=label||"Sẵn sàng";updateRenderButton();}
  function setProgress(value){$("renderProgress").style.width=Math.max(0,Math.min(100,Number(value||0)))+"%";}
  function showAuth(){if(state.connected){if(confirm("Đăng xuất tài khoản Nhachill khỏi plugin?"))call("nativeLogout");return;}$("authMessage").textContent="";setModal("authModal",true);}
  function submitLogin(){var email=$("authEmail").value.trim(),password=$("authPassword").value;if(!email||!password){$("authMessage").textContent="Hãy nhập email và mật khẩu.";return;}$("authMessage").textContent="Đang đăng nhập…";$("authLoginSubmit").disabled=true;call("nativeLogin",JSON.stringify({email:email,password:password}));$("authPassword").value="";}
  function submitOtp(){var code=$("authOtp").value.trim();if(!code){$("authMessage").textContent="Hãy nhập mã OTP.";return;}$("authMessage").textContent="Đang xác nhận…";$("authOtpSubmit").disabled=true;call("nativeVerifyOtp",JSON.stringify({email:$("otpEmail").textContent,code:code}));}
  function submitRender(event){
    event.preventDefault();if(!state.connected)return showAuth();if(!state.captured)return toast("Hãy chụp góc nhìn SketchUp trước.",true);
    var t=toolByCode(state.selectedCode);if(!t)return toast("Hãy chọn công cụ.",true);
    var payload={workflowCode:t.code,slot:t.slot||"2d",presetId:$("presetSelect").value,roomType:$("roomSelect").value,customPrompt:$("promptInput").value.trim(),qualityTier:$("qualitySelect").value,designName:$("designNameInput").value.trim()||"SketchUp View"};
    setBusy(true,"Đang gửi ảnh…");setProgress(6);state.resultUrl="";
    $("resultImage").removeAttribute("src");$("resultImage").parentElement.classList.remove("has-image");$("saveResultButton").disabled=true;$("openResultButton").disabled=true;
    call("nativeRender",JSON.stringify(payload));
  }
  function bind(){
    $("searchInput").oninput=function(){state.query=this.value;this.parentElement.classList.toggle("has-text",!!this.value);renderTools();};
    $("clearSearch").onclick=function(){$("searchInput").value="";state.query="";renderTools();};
    document.querySelectorAll(".filter-chip").forEach(function(b){b.onclick=function(){state.filter=b.dataset.filter;document.querySelectorAll(".filter-chip").forEach(function(x){x.classList.toggle("active",x===b);});renderTools();};});
    $("captureButton").onclick=function(){this.disabled=true;this.textContent="Đang chụp…";call("capture",JSON.stringify({aspectRatio:"16:9"}));};
    $("workflowSelect").onchange=function(){selectTool(this.value);};
    $("renderForm").onsubmit=submitRender;
    $("accountButton").onclick=showAuth;$("nativeLoginButton").onclick=showAuth;
    $("authClose").onclick=function(){setModal("authModal",false);};$("authLoginSubmit").onclick=submitLogin;$("authOtpSubmit").onclick=submitOtp;
    $("authModal").onclick=function(e){if(e.target===this)setModal("authModal",false);};
    $("studioButton").onclick=function(){call("openStudio");};$("workflowButton").onclick=function(){toast("Catalog workflow đã được tải từ tài khoản Nhachill.");};
    $("collapseButton").onclick=function(){var s=$("sidebar");s.classList.toggle("expanded");document.body.classList.toggle("sidebar-open",s.classList.contains("expanded"));};
    $("modalClose").onclick=closeToolModal;$("modalCancel").onclick=closeToolModal;$("modalOpen").onclick=function(){if(state.modalTool){selectTool(state.modalTool.code);closeToolModal();}};
    $("openResultButton").onclick=function(){if(state.resultUrl)call("openExternalUrl",state.resultUrl);};
    $("saveResultButton").onclick=function(){if(state.resultUrl)call("nativeSaveResult",state.resultUrl);};
    document.addEventListener("keydown",function(e){if(e.key==="Escape"){setModal("authModal",false);closeToolModal();}});
  }

  window.NhachillStudio={receive:function(name,data){
    data=data||{};
    if(name==="bootstrap"){$("versionText").textContent="v"+data.version;call("nativeAuthStatus");}
    if(name==="capture"&&data.imageBase64){$("capturePreview").src="data:"+(data.mimeType||"image/png")+";base64,"+data.imageBase64;$("captureStage").classList.add("has-image");state.captured=true;$("captureState").textContent=data.width+" × "+data.height;$("captureButton").disabled=false;$("captureButton").textContent="Chụp lại";updateRenderButton();toast("Đã chụp góc nhìn SketchUp.");}
    if(name==="nativeAuth"){
      state.connected=data.state==="connected";state.email=data.email||"";
      $("nativeSessionText").textContent=state.connected?(state.email||"Đã kết nối"):(data.state==="otp_required"?"Chờ OTP":"Chưa đăng nhập");
      document.querySelector(".native-session").classList.toggle("connected",state.connected);$("nativeLoginButton").textContent=state.connected?"Đăng xuất":"Đăng nhập";
      if(data.state==="otp_required"){$("loginStep").hidden=true;$("otpStep").hidden=false;$("otpEmail").textContent=data.email||$("authEmail").value;$("authLoginSubmit").disabled=false;$("authMessage").textContent="Nhập mã OTP để hoàn tất đăng nhập.";}
      if(state.connected){setModal("authModal",false);$("loginStep").hidden=false;$("otpStep").hidden=true;$("authLoginSubmit").disabled=false;$("authOtpSubmit").disabled=false;call("nativeLoadCatalog");toast("Đã kết nối tài khoản Nhachill.");}
      updateRenderButton();
    }
    if(name==="nativeAuthError"){$("authMessage").textContent=data.message||"Đăng nhập thất bại.";$("authLoginSubmit").disabled=false;$("authOtpSubmit").disabled=false;}
    if(name==="nativeCatalog"){var workflows=Array.isArray(data.workflows)?data.workflows:(data.workflows&&data.workflows.workflows)||[];var presets=Array.isArray(data.presets)?data.presets:(data.presets&&data.presets.presets)||[];var rooms=Array.isArray(data.roomTypes)?data.roomTypes:(data.roomTypes&&(data.roomTypes.room_types||data.roomTypes.roomTypes))||[];mergeCatalog(workflows);state.presets=presets;state.rooms=rooms;state.quota=data.quota&&data.quota.data?data.quota.data:data.quota||null;populateControls();toast("Đã tải công cụ, phong cách và quota.");}
    if(name==="nativeCatalogError"){toast(data.message||"Không tải được catalog.",true);}
    if(name==="nativeJob"){
      var status=data.status||"";setProgress(data.progress||0);
      if(status==="uploading"||status==="queued"||status==="processing"){setBusy(true,status==="uploading"?"Đang tải ảnh…":status==="queued"?"Đang xếp hàng…":"AI đang render…");}
      if(status==="done"){setBusy(false,"Hoàn thành");setProgress(100);state.resultUrl=data.outputUrl||"";if(state.resultUrl){$("resultImage").src=state.resultUrl;$("resultImage").parentElement.classList.add("has-image");$("saveResultButton").disabled=false;$("openResultButton").disabled=false;}toast("Render đã hoàn thành.");call("nativeLoadCatalog");}
      if(status==="failed"){setBusy(false,"Render thất bại");setProgress(0);toast(data.error||data.message||"Render thất bại.",true);}
    }
    if(name==="nativeSaved")toast("Đã lưu kết quả: "+data.path);
    if(name==="nativeSaveError")toast(data.message||"Không lưu được ảnh kết quả.",true);
    if(name==="error"){setBusy(false,"Có lỗi");$("captureButton").disabled=false;$("captureButton").textContent="Chụp góc nhìn";toast(data.message||"Có lỗi.",true);}
  }};

  bind();renderTools();populateControls();if(bridge("appReady"))call("appReady");else setTimeout(function(){call("appReady");},80);
})();
