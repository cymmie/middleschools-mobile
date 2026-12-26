import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/crypto_keys.dart';
import '../../host/push_calls.dart';
import '../../host/offline.dart';

/// Approved Login exact: big logo, MiddleSchools, Learn Grow
/// Succeed, Welcome back, Email, Password with eye, Forgot
/// password, black Log In, or, New to MiddleSchools Create
/// account. Register approved with no date of birth, never asked:
/// full name, email, password, school from 68 in Saki, class.
class LoginScreen extends StatefulWidget {
  final VoidCallback onSignedIn;
  const LoginScreen({super.key, required this.onSignedIn});
  @override State<LoginScreen> createState()=>_LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> {
  final email=TextEditingController(); final password=TextEditingController();
  final name=TextEditingController(); final classLevel=TextEditingController();
  bool busy=false; bool signup=false; bool showPassword=false; bool acceptedTerms=false;
  String? school; List<dynamic> schools=[];
  @override void initState(){super.initState();loadSchools();}
  Future<void> loadSchools() async {
    try{ final r=await ApiClient.instance.getJson('/api/schools');
      if(mounted) setState(()=>schools=((r as Map)['schools'] as List?)??[]);
    }catch(_){}
  }
  Future<void> submit() async {
    if(busy) return; setState(()=>busy=true);
    try{
      if(signup){
        if(!acceptedTerms) throw ApiException('Accept the Terms and Conditions to create your account.',400);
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
  void showTerms()=>showDialog(context:context,builder:(c)=>AlertDialog(
    title:const Text('Terms and Conditions'),
    content:const SingleChildScrollView(child:Text(
      'MiddleSchools is for secondary school students in Saki, Oyo State.\n\n'
      '1. Use your real name, school and class.\n'
      '2. Be kind. No bullying, threats, hate, or harassment.\n'
      '3. No nudity, sexual content, gambling, drugs, violence, or exam malpractice.\n'
      '4. Do not share another student private information, photos, or messages without permission.\n'
      '5. Do not impersonate another student, teacher, school, or MiddleSchools official.\n'
      '6. Posts, stories, comments, clubs and events must be school appropriate.\n'
      '7. MiddleSchools may remove content and suspend or delete accounts that break these rules.\n'
      '8. Premium is ₦1,000 for 30 days. Promote prices are shown before payment.\n'
      '9. Keep your password private. You are responsible for activity on your account.\n'
      '10. By creating an account you accept these Terms and Conditions and the Community Standards.')),
    actions:[FilledButton(onPressed:(){
      setState(()=>acceptedTerms=true); Navigator.pop(c);
    },child:const Text('I accept'))]));
  InputDecoration field(String hint,IconData icon,{Widget? suffix})=>InputDecoration(
    hintText:hint,prefixIcon:Icon(icon),suffixIcon:suffix,
    filled:true,fillColor:Colors.white,
    border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),
      borderSide:const BorderSide(color:MsColors.line)),
    enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(14),
      borderSide:const BorderSide(color:MsColors.line)),
    focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(14),
      borderSide:const BorderSide(color:MsColors.black,width:1.4)));
  Widget label(String text)=>Padding(padding:const EdgeInsets.only(bottom:8),
    child:Text(text,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800)));
  Widget passwordField(String hint)=>TextField(controller:password,
    obscureText:!showPassword,onSubmitted:(_)=>submit(),
    decoration:field(hint,Icons.lock_outline,suffix:IconButton(
      icon:Icon(showPassword?Icons.visibility_off_outlined:Icons.visibility_outlined),
      onPressed:()=>setState(()=>showPassword=!showPassword))));
  @override Widget build(BuildContext c)=>Scaffold(body:SafeArea(
    child:ListView(padding:const EdgeInsets.fromLTRB(28,28,28,24),children:[
      Center(child:ClipRRect(borderRadius:BorderRadius.circular(28),
        child:Image.asset('assets/icon/icon-512.png',width:132,height:132,fit:BoxFit.cover))),
      const SizedBox(height:18),
      const Center(child:Text('MiddleSchools',
        style:TextStyle(fontSize:36,fontWeight:FontWeight.w900))),
      const SizedBox(height:6),
      const Center(child:Text('Learn - Grow - Succeed',
        style:TextStyle(color:MsColors.muted,fontSize:16))),
      const SizedBox(height:34),
      if(!signup) ...[
        const Text('Welcome back',style:TextStyle(fontSize:32,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),
        const Text('Log in to your school community.',
          style:TextStyle(color:MsColors.muted,fontSize:16)),
        const SizedBox(height:26),
        label('Email'),
        TextField(controller:email,keyboardType:TextInputType.emailAddress,
          decoration:field('Enter your email',Icons.mail_outline)),
        const SizedBox(height:18),
        label('Password'),
        passwordField('Enter your password'),
        const SizedBox(height:12),
        Align(alignment:Alignment.centerRight,child:InkWell(
          onTap:()=>snack(c,'Forgot password recovery is handled by MiddleSchools support. Call +2348022686075.'),
          child:Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
            const Text('Forgot password?',style:TextStyle(fontWeight:FontWeight.w700)),
            const SizedBox(height:3),
            Row(mainAxisSize:MainAxisSize.min,children:[
              for(final col in [MsColors.yellow,MsColors.red,MsColors.green])
                Container(width:38,height:3,color:col)]),
          ]))),
        const SizedBox(height:22),
        FilledButton(
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:18),
            shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
          onPressed:busy?null:submit,
          child:Text(busy?'Please wait...':'Log In',
            style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
        const SizedBox(height:26),
        const Row(children:[Expanded(child:Divider()),Padding(
          padding:EdgeInsets.symmetric(horizontal:14),
          child:Text('or',style:TextStyle(color:MsColors.muted))),
          Expanded(child:Divider())]),
        const SizedBox(height:22),
        const Center(child:Text('New to MiddleSchools?',style:TextStyle(fontSize:16))),
        const SizedBox(height:8),
        Center(child:InkWell(onTap:()=>setState(()=>signup=true),
          child:Column(children:[
            const Text('Create account',
              style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
            const SizedBox(height:4),
            Row(mainAxisSize:MainAxisSize.min,children:[
              for(final col in [MsColors.yellow,MsColors.red,MsColors.green])
                Container(width:44,height:3,color:col)]),
          ]))),
      ] else ...[
        Container(padding:const EdgeInsets.all(5),
          decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(18)),
          child:Row(children:[
            Expanded(child:InkWell(onTap:()=>setState(()=>signup=false),
              child:Container(padding:const EdgeInsets.symmetric(vertical:13),
                alignment:Alignment.center,
                child:const Text('Log in',style:TextStyle(fontSize:17,fontWeight:FontWeight.w700))))),
            Expanded(child:Container(padding:const EdgeInsets.symmetric(vertical:13),
              alignment:Alignment.center,
              decoration:BoxDecoration(color:MsColors.black,borderRadius:BorderRadius.circular(14)),
              child:const Text('Register',style:TextStyle(color:Colors.white,
                fontSize:17,fontWeight:FontWeight.w900)))),
          ])),
        const SizedBox(height:22),
        Container(padding:const EdgeInsets.all(20),
          decoration:BoxDecoration(color:const Color(0xFFFBF8F2),
            borderRadius:BorderRadius.circular(22),
            border:Border.all(color:MsColors.line)),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Container(width:48,height:48,
                decoration:const BoxDecoration(color:Color(0xFFFFF0C2),shape:BoxShape.circle),
                child:const Icon(Icons.person_add_outlined)),
              const SizedBox(width:12),
              const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('New here? Create account',
                  style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
                Text('Join your school community in seconds.',
                  style:TextStyle(color:MsColors.muted)),
              ])),
            ]),
            const SizedBox(height:20),
            label('Full name'),
            TextField(controller:name,
              decoration:field('e.g. Adaeze Okafor',Icons.person_outline)),
            const SizedBox(height:16),
            label('Email'),
            TextField(controller:email,keyboardType:TextInputType.emailAddress,
              decoration:field('you@example.com',Icons.mail_outline)),
            const SizedBox(height:16),
            label('Password'),
            passwordField('Create a password'),
            const SizedBox(height:16),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                label('School'),
                DropdownButtonFormField<String>(value:school,isExpanded:true,
                  decoration:field('Choose from 68 schools in Saki',Icons.apartment_outlined),
                  items:[for(final s in schools)
                    DropdownMenuItem(value:'$s',child:Text('$s',overflow:TextOverflow.ellipsis))],
                  onChanged:(v)=>setState(()=>school=v)),
              ])),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                label('Class'),
                TextField(controller:classLevel,
                  decoration:field('e.g. JSS 1A',Icons.menu_book_outlined)),
              ])),
            ]),
            const SizedBox(height:14),
            const Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Icon(Icons.info_outline,color:MsColors.green,size:19),SizedBox(width:8),
              Expanded(child:Text('Only the 68 secondary schools in Saki, Oyo State',
                style:TextStyle(color:MsColors.muted))),
            ]),
            const SizedBox(height:16),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Checkbox(value:acceptedTerms,activeColor:MsColors.black,
                onChanged:(v)=>setState(()=>acceptedTerms=v??false)),
              Expanded(child:Padding(padding:const EdgeInsets.only(top:12),
                child:Wrap(children:[
                  const Text('I accept the ',style:TextStyle(fontSize:15)),
                  InkWell(onTap:showTerms,child:const Text('Terms and Conditions',
                    style:TextStyle(fontSize:15,fontWeight:FontWeight.w900,
                      decoration:TextDecoration.underline))),
                  const Text(' and Community Standards.',style:TextStyle(fontSize:15)),
                ]))),
            ]),
            const SizedBox(height:12),
            SizedBox(width:double.infinity,child:FilledButton(
              style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:17),
                shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
              onPressed:(busy||!acceptedTerms)?null:submit,
              child:Text(busy?'Please wait...':'Create account',
                style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900)))),
          ])),
        const SizedBox(height:18),
        const Center(child:Text('MiddleSchools - Saki, Oyo State',
          style:TextStyle(color:MsColors.muted))),
      ],
      const SizedBox(height:30),
      Row(children:[
        for(final col in [MsColors.yellow,MsColors.red,MsColors.green])
          Expanded(child:Container(height:4,color:col))]),
    ])));
}
