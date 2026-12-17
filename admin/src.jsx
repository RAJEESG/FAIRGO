import React,{useEffect,useMemo,useState} from 'react';
import{createRoot}from'react-dom/client';
import{createClient}from'@supabase/supabase-js';
import'./style.css';

const url=import.meta.env.VITE_SUPABASE_URL;
const key=import.meta.env.VITE_SUPABASE_ANON_KEY;
const db=createClient(url,key);
const tabs=['Overview','Fare Rules','Locations','Vehicles','Users','Journeys','Complaints','Audit Log'];

function App(){
 const [session,setSession]=useState(null),[profile,setProfile]=useState(null);
 const [tab,setTab]=useState('Overview'),[busy,setBusy]=useState(false),[msg,setMsg]=useState('');
 const [data,setData]=useState({rules:[],countries:[],states:[],cities:[],vehicles:[],users:[],trips:[],complaints:[],audit:[]});
 const [loginEmail,setLoginEmail]=useState(''),[loginPass,setLoginPass]=useState('');
 const [country,setCountry]=useState({code:'IN',name:'India',currency_code:'INR',active:true});
 const [state,setState]=useState({country_code:'IN',code:'KL',name:'Kerala',active:true});
 const [city,setCity]=useState({state_id:'',code:'',name:'',active:true});
 const [vehicle,setVehicle]=useState({code:'',display_name:'',description:'',fare_mode:'manual_review',active:true});

 useEffect(()=>{
   db.auth.getSession().then(({data})=>setSession(data.session));
   const {data:{subscription}}=db.auth.onAuthStateChange((_e,s)=>setSession(s));
   return()=>subscription.unsubscribe();
 },[]);
 useEffect(()=>{if(session)loadAll();else{setProfile(null);}},[session]);

 async function loadAll(){
   setBusy(true);setMsg('');
   const u=session?.user?.id;
   if(u){
     const {data:p,error:pe}=await db.from('profiles').select('*').eq('id',u).maybeSingle();
     if(pe){setMsg(pe.message);setBusy(false);return;}
     setProfile(p);
     if(!p||!['admin','reviewer'].includes(p.role)){setMsg('This account does not have admin/reviewer permission. Ask the project owner to grant access.');setBusy(false);return;}
   }
   const tables=[
    ['rules','fare_rules'],['countries','countries'],['states','states'],['cities','cities'],
    ['vehicles','vehicle_categories'],['users','profiles'],['trips','trip_sessions'],
    ['complaints','fare_reports'],['audit','admin_audit_log']
   ];
   const results=await Promise.all(tables.map(async([k,t])=>{
     const {data,error}=await db.from(t).select('*').order('created_at',{ascending:false}).limit(500);
     return [k,error?[]:(data||[]),error];
   }));
   const next={...data};
   for(const [k,v,e] of results){next[k]=v;if(e)setMsg(e.message);}
   setData(next);setBusy(false);
 }
 async function signIn(e){e.preventDefault();setBusy(true);const{error}=await db.auth.signInWithPassword({email:loginEmail,password:loginPass});setMsg(error?.message||'');setBusy(false);}
 async function audit(action,type,id,details={}){
   await db.from('admin_audit_log').insert({actor_id:session.user.id,action,entity_type:type,entity_id:id?String(id):null,details});
 }
 async function signOut(){await db.auth.signOut();setSession(null);}
 async function approveRule(rule,approved){
   setBusy(true);
   const {error}=await db.from('fare_rules').update({
     approved,legal_status:approved?'verified_current':'needs_review',
     verified_at:approved?new Date().toISOString():null,
     verified_by:approved?session.user.id:null
   }).eq('id',rule.id);
   if(error)setMsg(error.message);
   else{await audit(approved?'approved':'revoked','fare_rule',rule.id,{notification_reference:rule.notification_reference});setMsg(approved?'Rule approved for app use.':'Rule approval revoked.');}
   await loadAll();
 }
 async function addRecord(table,payload,type){
   setBusy(true);const{data:created,error}=await db.from(table).insert(payload).select().single();
   if(error)setMsg(error.message);else{await audit('created',type,created?.id||created?.code,payload);setMsg('Record created.');}
   await loadAll();
 }
 async function setActive(table,id,active,type){
   const keyField=type==='country'?'code':'id';
   const{error}=await db.from(table).update({active}).eq(keyField,id);
   if(error)setMsg(error.message);else{await audit(active?'activated':'deactivated',type,id);setMsg('Status updated.');}
   await loadAll();
 }
 const kpis=useMemo(()=>[
   ['Fare rules',data.rules.length],['Pending review',data.rules.filter(x=>!x.approved).length],
   ['Registered users',data.users.length],['Journeys',data.trips.length],
   ['Open complaints',data.complaints.filter(x=>x.status==='open').length]
 ],[data]);
 if(!session)return <div className="loginShell"><form className="login" onSubmit={signIn}><div className="brandMark">FG</div><h1>FAIRGO Control Center</h1><p>Secure administration portal</p><label>Email<input type="email" required value={loginEmail} onChange={e=>setLoginEmail(e.target.value)}/></label><label>Password<input type="password" required value={loginPass} onChange={e=>setLoginPass(e.target.value)}/></label><button disabled={busy}>Sign in</button>{msg&&<p className="message">{msg}</p>}</form></div>;
 if(!profile||!['admin','reviewer'].includes(profile.role))return <main className="denied"><h1>Access not enabled</h1><p>{msg||'Checking your role...'}</p><button onClick={signOut}>Sign out</button></main>;

 return <div className="layout">
  <aside><div className="brand"><div className="brandMark">FG</div><div><b>FAIRGO</b><small>CONTROL CENTER</small></div></div>
   <nav>{tabs.map(t=><button key={t} className={tab===t?'selected':''} onClick={()=>setTab(t)}>{t}</button>)}</nav>
   <div className="sideBottom"><small>{profile.email}<br/>Role: {profile.role}</small><button className="ghost" onClick={signOut}>Sign out</button></div>
  </aside>
  <main className="content">
   <header><div><h1>{tab}</h1><p>Transport fare transparency administration</p></div><button className="ghost" onClick={loadAll}>{busy?'Refreshing…':'Refresh data'}</button></header>
   {msg&&<div className="message">{msg}</div>}
   {busy&&<div className="loading">Loading records…</div>}
   {tab==='Overview'&&<><div className="kpis">{kpis.map(([n,v])=><div className="kpi" key={n}><span>{n}</span><b>{v}</b></div>)}</div><section><h2>Publishing safeguards</h2><ul><li>Only rules with verified source, current effective dates and reviewer approval should be published.</li><li>Media reports and committee recommendations are not legal fare notifications.</li><li>Market estimates must never be labelled as government-approved fares.</li><li>Location history is sensitive personal data; restrict access and retention.</li></ul></section><section><h2>Recent fare rules</h2><RuleTable rules={data.rules.slice(0,8)} onApprove={approveRule}/></section></>}
   {tab==='Fare Rules'&&<section><h2>Fare rule review queue</h2><p>Review the primary source and amendment status before approving.</p><RuleTable rules={data.rules} onApprove={approveRule}/></section>}
   {tab==='Locations'&&<><section><h2>Add country</h2><form className="inlineForm" onSubmit={e=>{e.preventDefault();addRecord('countries',country,'country')}}><input placeholder="Code" value={country.code} onChange={e=>setCountry({...country,code:e.target.value.toUpperCase()})}/><input placeholder="Country name" value={country.name} onChange={e=>setCountry({...country,name:e.target.value})}/><input placeholder="Currency" value={country.currency_code} onChange={e=>setCountry({...country,currency_code:e.target.value.toUpperCase()})}/><button>Add country</button></form><DataTable rows={data.countries} cols={['code','name','currency_code','active']} action={r=><button className="small" onClick={()=>setActive('countries',r.code,!r.active)}>{r.active?'Deactivate':'Activate'}</button>}/></section>
   <section><h2>Add state</h2><form className="inlineForm" onSubmit={e=>{e.preventDefault();addRecord('states',state,'state')}}><input placeholder="Country code" value={state.country_code} onChange={e=>setState({...state,country_code:e.target.value.toUpperCase()})}/><input placeholder="State code" value={state.code} onChange={e=>setState({...state,code:e.target.value.toUpperCase()})}/><input placeholder="State name" value={state.name} onChange={e=>setState({...state,name:e.target.value})}/><button>Add state</button></form><DataTable rows={data.states} cols={['country_code','code','name','active']} action={r=><button className="small" onClick={()=>setActive('states',r.id,!r.active)}>{r.active?'Deactivate':'Activate'}</button>}/></section>
   <section><h2>Add city</h2><form className="inlineForm" onSubmit={e=>{e.preventDefault();addRecord('cities',city,'city')}}><select required value={city.state_id} onChange={e=>setCity({...city,state_id:e.target.value})}><option value="">Select state</option>{data.states.map(s=><option key={s.id} value={s.id}>{s.name} ({s.code})</option>)}</select><input required placeholder="City code" value={city.code} onChange={e=>setCity({...city,code:e.target.value.toUpperCase()})}/><input required placeholder="City name" value={city.name} onChange={e=>setCity({...city,name:e.target.value})}/><button>Add city</button></form><DataTable rows={data.cities} cols={['state_id','code','name','active']} action={r=><button className="small" onClick={()=>setActive('cities',r.id,!r.active)}>{r.active?'Deactivate':'Activate'}</button>}/></section></>}
   {tab==='Vehicles'&&<section><h2>Vehicle categories</h2><form className="inlineForm" onSubmit={e=>{e.preventDefault();addRecord('vehicle_categories',vehicle,'vehicle_category')}}><input required placeholder="Code (e.g. auto)" value={vehicle.code} onChange={e=>setVehicle({...vehicle,code:e.target.value.toLowerCase().replaceAll(' ','_')})}/><input required placeholder="Display name" value={vehicle.display_name} onChange={e=>setVehicle({...vehicle,display_name:e.target.value})}/><select value={vehicle.fare_mode} onChange={e=>setVehicle({...vehicle,fare_mode:e.target.value})}><option value="regulated">Regulated fare</option><option value="market_estimate">Market estimate</option><option value="manual_review">Manual review</option></select><input placeholder="Description" value={vehicle.description} onChange={e=>setVehicle({...vehicle,description:e.target.value})}/><button>Add vehicle</button></form><DataTable rows={data.vehicles} cols={['code','display_name','fare_mode','active']} action={r=><button className="small" onClick={()=>setActive('vehicle_categories',r.code,!r.active)}>{r.active?'Deactivate':'Activate'}</button>}/></section>}
   {tab==='Users'&&<section><h2>Registered profiles</h2><DataTable rows={data.users} cols={['email','phone','role','created_at']}/></section>}
   {tab==='Journeys'&&<section><h2>Trip sessions</h2><DataTable rows={data.trips} cols={['id','user_id','vehicle_category','status','gps_distance_km','waiting_minutes','started_at','ended_at']}/></section>}
   {tab==='Complaints'&&<section><h2>Fare complaints</h2><DataTable rows={data.complaints} cols={['id','user_id','trip_id','description','status','created_at']}/></section>}
   {tab==='Audit Log'&&<section><h2>Administrative activity</h2><DataTable rows={data.audit} cols={['actor_id','action','entity_type','entity_id','created_at']}/></section>}
   <footer>FAIRGO • Internal administration • Verify source evidence before publishing fares</footer>
  </main>
 </div>
}
function RuleTable({rules,onApprove}){
 if(!rules.length)return <p className="empty">No fare rules found.</p>;
 return <div className="tableWrap"><table><thead><tr><th>Region</th><th>Vehicle / Variant</th><th>Formula</th><th>Effective</th><th>Source evidence</th><th>Status</th><th>Action</th></tr></thead><tbody>{rules.map(r=><tr key={r.id}><td>{r.country_code}/{r.state_code||'-'}/{r.city_code||'-'}</td><td>{r.vehicle_category}<small>{r.fare_variant||'standard'}</small></td><td>{r.formula_type||'per_km'}</td><td>{r.effective_from} – {r.effective_to||'open'}</td><td>{r.source_url?<a href={r.source_url} target="_blank" rel="noreferrer">Open source</a>:'Missing source'}<small>{r.notification_reference||'No notification reference'}</small></td><td><span className={r.approved?'pill good':'pill pending'}>{r.approved?'Approved':'Pending'}</span><small>{r.legal_status||'needs_review'}</small></td><td><button className="small" onClick={()=>onApprove(r,!r.approved)}>{r.approved?'Revoke':'Approve'}</button></td></tr>)}</tbody></table></div>
}
function DataTable({rows,cols,action}){
 if(!rows?.length)return <p className="empty">No records yet.</p>;
 return <div className="tableWrap"><table><thead><tr>{cols.map(c=><th key={c}>{c.replaceAll('_',' ')}</th>)}{action&&<th>Action</th>}</tr></thead><tbody>{rows.map((r,i)=><tr key={r.id||r.code||i}>{cols.map(c=><td key={c}>{typeof r[c]==='object'?JSON.stringify(r[c]):String(r[c]??'—')}</td>)}{action&&<td>{action(r)}</td>}</tr>)}</tbody></table></div>
}
createRoot(document.getElementById('root')).render(<App/>);
