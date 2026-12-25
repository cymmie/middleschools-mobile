
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/crypto_keys.dart';
import '../../host/push_calls.dart';
import '../../host/offline.dart';
class LoginScreen extends StatefulWidget {
  final VoidCallback onSignedIn;
  const LoginScreen({super.key, required this.onSignedIn});
  @override State<LoginScreen> createState()=>_LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> {
  final email=TextEditingController(); final password=TextEditingController();
  final name=TextEditingController(); final classLevel=TextEditingController();
  bool busy=false; bool signup=false; String? school; List<dynamic> schools=[];
  @override void initState(){super.initState();loadSchools();}
  Future<void> loadSchools() async {
    try{ final r=await ApiClient.instance.getJson('/api/schools');
      setState(()=>schools=((r as Map)['schools'] as List?)??[]);
    }catch(_){}
  }
  Future<void> submit() async {
    if(busy) return; setState(()=>busy=true);
    try{
      if(signup){
        if(school==null) throw ApiException('Choose your school from the list.',400);
        await ApiClient.instance.signup({'name':name.text.trim(),'email':email.text.trim(),
          'password':password.text,'school':school,'classLevel':classLevel.text.trim()});
      } else {
        await ApiClient.instance.login(email.text,password.text);
      }
      try{ await KeyService.instance.syncWithPassword(password.text); }catch(_){}
      try{ await Outbox.flush(); }catch(_){}
      try{ await PushCalls.init(); }catch(_){}
      widget.onSignedIn();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>busy=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(body:SafeArea(child:ListView(
    padding:const EdgeInsets.all(24),children:[
      const SizedBox(height:30),const Center(child:MsLogo()),const SizedBox(height:10),
      const Center(child:Text('Built for students. Built for the future.',style:TextStyle(color:MsColors.muted))),
      const SizedBox(height:14),const AccentArcs(),const SizedBox(height:28),
      if(signup) ...[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Full name',prefixIcon:Icon(Icons.person_outline))),
        const SizedBox(height:12),
        DropdownButtonFormField<String>(value:school,isExpanded:true,
          decoration:const InputDecoration(labelText:'School in Saki, Oyo State'),
          items:[for(final s in schools) DropdownMenuItem(value:'$s',child:Text('$s',overflow:TextOverflow.ellipsis))],
          onChanged:(v)=>setState(()=>school=v)),
        const SizedBox(height:12),
        TextField(controller:classLevel,decoration:const InputDecoration(labelText:'Class, for example SS2 Science',prefixIcon:Icon(Icons.groups_outlined))),
        const SizedBox(height:12),
      ],
      TextField(controller:email,keyboardType:TextInputType.emailAddress,
        decoration:const InputDecoration(labelText:'Email',prefixIcon:Icon(Icons.mail_outline))),
      const SizedBox(height:12),
      TextField(controller:password,obscureText:true,onSubmitted:(_)=>submit(),
        decoration:const InputDecoration(labelText:'Password',prefixIcon:Icon(Icons.lock_outline))),
      const SizedBox(height:18),
      FilledButton(onPressed:busy?null:submit,
        child:Text(busy?'Please wait...':signup?'Create account':'Log in')),
      TextButton(onPressed:()=>setState(()=>signup=!signup),
        child:Text(signup?'Already have an account? Log in':'New student? Create account')),
      if(!signup) const Padding(padding:EdgeInsets.only(top:8),child:Text(
        'Forgot password recovery is handled by MiddleSchools support for now. Call support from Settings after login, or ask your school admin.',
        textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted,fontSize:12))),
    ])));
}
