import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/deep_links.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/crypto_keys.dart';
import '../../host/push_calls.dart';
import '../../host/offline.dart';
import 'confirm_email_screen.dart';

/// Approved Login exact: big logo, MiddleSchools, Learn Grow
/// Succeed, Welcome back, Email, Password with eye, Forgot
/// password, black Log In, or, New to MiddleSchools Create
/// account. Register approved with no date of birth, never asked:
/// full name, email, password, school from 68 in Saki, class.
/// Registration classes exactly as the webpage: no A/B arms.
/// Server-declared through /api/schools (feature host), so this
/// list can change without an app rebuild; this is the offline
/// fallback and must stay identical to the webpage list.
const registrationClassesFallback = <String>[
  'JSS 1', 'JSS 2', 'JSS 3', 'SSS 1', 'SSS 2', 'SSS 3',
  'Teacher', 'Parent / Guardian',
];
List<String> registrationClassOptions(dynamic declared) {
  if (declared is List) {
    final out = <String>[];
    for (final v in declared) {
      final s = '$v'.trim();
      if (s.isNotEmpty && s.length <= 30 && !out.contains(s)) out.add(s);
      if (out.length >= 24) break;
    }
    if (out.isNotEmpty) return out;
  }
  return registrationClassesFallback;
}
class LoginScreen extends StatefulWidget {
  final VoidCallback onSignedIn;
  const LoginScreen({super.key, required this.onSignedIn});
  @override State<LoginScreen> createState()=>_LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> {
  final email=TextEditingController(); final password=TextEditingController();
  final name=TextEditingController(); String? classLevel;
  bool busy=false; bool signup=false; bool showPassword=false; bool acceptedTerms=false;
  String? school; List<dynamic> schools=[];
  List<String> classes=registrationClassesFallback;
  @override void initState(){super.initState();loadSchools();}
  @override void dispose(){email.dispose();password.dispose();name.dispose();super.dispose();}
  Future<void> loadSchools() async {
    try{ final r=await ApiClient.instance.getJson('/api/schools');
      if(mounted) setState((){
        schools=((r as Map)['schools'] as List?)??[];
        classes=registrationClassOptions(r['classes']);
        if(classLevel!=null && !classes.contains(classLevel)) classLevel=null;
      });
    }catch(_){}
  }
  Future<void> submit() async {
    if(busy) return; setState(()=>busy=true);
    try{
      if(signup){
        if(!acceptedTerms) throw ApiException('Accept the Terms and Conditions to create your account.',400);
        if(school==null) throw ApiException('Choose your school from the list.',400);
        if(classLevel==null) throw ApiException('Choose your class from the list.',400);
        // source mobile: Brevo emails a 6-digit confirmation
        // code; the Confirm your email section validates it.
        await ApiClient.instance.signup({'name':name.text.trim(),'email':email.text.trim(),
          'password':password.text,'school':school,'classLevel':classLevel ?? '',
          'source':'mobile','ref':await MsDeepLinks.inviteRef() ?? ''});
        await MsDeepLinks.clearInviteRef();
      } else {
        await ApiClient.instance.login(email.text,password.text);
      }
      try{ await KeyService.instance.syncWithPassword(password.text); }catch(_){}
      try{ await Outbox.flush(); }catch(_){}
      try{ await PushCalls.init(); }catch(_){}
      // Distinct Confirm your email section for new/unconfirmed
      // accounts. Continue never locks the student out.
      if(ApiClient.instance.emailConfirmationRequired && mounted){
        if(mounted) setState(()=>busy=false);
        await Navigator.of(context).push(MaterialPageRoute(
          builder:(_)=>ConfirmEmailScreen(
            email:ApiClient.instance.myEmail.isNotEmpty
                ? ApiClient.instance.myEmail : email.text.trim(),
            onContinue:(){
              Navigator.of(context).pop();
              widget.onSignedIn();
            })));
        return;
      }
      widget.onSignedIn();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>busy=false);
  }
  void showForgotPassword(BuildContext c) {
    final emailCtl = TextEditingController(text: email.text.trim());
    final codeCtl = TextEditingController();
    final newCtl = TextEditingController();
    final confirmCtl = TextEditingController();
    var sent = false; var working = false;
    showDialog(context: c, builder: (dc) => StatefulBuilder(
      builder: (dc, setLocal) => AlertDialog(
        title: Text(sent ? 'Reset password' : 'Forgot password?'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sent
              ? 'Enter the 8 digit code from your email. It expires in 30 minutes.'
              : 'Enter your account email. We will send a reset code and link from our no-reply email.'),
            const SizedBox(height: 14),
            TextField(controller: emailCtl,
              keyboardType: TextInputType.emailAddress,
              decoration: field('Enter your email', ExpoIcons.mail_outline)),
            if (sent) ...[
              const SizedBox(height: 12),
              TextField(controller: codeCtl,
                keyboardType: TextInputType.number,
                decoration: field('8 digit reset code', ExpoIcons.lock_outline)),
              const SizedBox(height: 12),
              TextField(controller: newCtl, obscureText: true,
                decoration: field('New password', ExpoIcons.lock_outline)),
              const SizedBox(height: 12),
              TextField(controller: confirmCtl, obscureText: true,
                decoration: field('Confirm new password', ExpoIcons.lock_outline)),
            ],
          ])),
        actions: [
          TextButton(onPressed: working ? null : () => Navigator.pop(dc),
            child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MsColors.black,
              foregroundColor: Colors.white),
            onPressed: working ? null : () async {
              setLocal(() => working = true);
              try {
                if (!sent) {
                  final msg = await ApiClient.instance
                      .forgotPassword(emailCtl.text);
                  if (!dc.mounted) return;
                  setLocal(() { sent = true; working = false; });
                  snack(dc, msg);
                } else {
                  if (newCtl.text != confirmCtl.text) {
                    throw ApiException('New passwords do not match.', 400);
                  }
                  final msg = await ApiClient.instance.resetPassword(
                      emailCtl.text, codeCtl.text, newCtl.text);
                  if (!dc.mounted) return;
                  Navigator.pop(dc);
                  email.text = emailCtl.text.trim();
                  password.clear();
                  if (mounted) snack(context, msg);
                }
              } catch (e) {
                if (dc.mounted) {
                  setLocal(() => working = false);
                  snack(dc, '$e');
                }
              }
            },
            child: Text(working ? 'Please wait...'
                : sent ? 'Reset password' : 'Send reset code')),
        ])));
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
    hintText:hint,
    hintStyle:const TextStyle(color:Color(0xFF9A9A9A),fontWeight:FontWeight.w600,fontSize:15),
    prefixIcon:Icon(icon,size:22,color:MsColors.black),suffixIcon:suffix,
    filled:true,fillColor:Colors.white,
    contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:18),
    border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
      borderSide:const BorderSide(color:MsColors.line)),
    enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
      borderSide:const BorderSide(color:MsColors.line)),
    focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),
      borderSide:const BorderSide(color:MsColors.black,width:1.6)));
  Widget label(String text)=>Padding(padding:const EdgeInsets.only(bottom:8),
    child:Text(text,style:const TextStyle(fontSize:15.5,fontWeight:FontWeight.w900)));
  Widget passwordField(String hint)=>TextField(controller:password,
    obscureText:!showPassword,onSubmitted:(_)=>submit(),
    autofillHints:[signup?AutofillHints.newPassword:AutofillHints.password],
    textInputAction:TextInputAction.done,
    decoration:field(hint,ExpoIcons.lock_outline,suffix:IconButton(
      icon:Icon(showPassword?ExpoIcons.visibility_off_outlined:ExpoIcons.visibility_outlined),
      onPressed:()=>setState(()=>showPassword=!showPassword))));
  @override Widget build(BuildContext c)=>Theme(data:msTheme(Brightness.light),child:Scaffold(backgroundColor:const Color(0xFFFFFEF9),body:Stack(children:[
    const MsLoginStripes(),
    SafeArea(child:ListView(padding:const EdgeInsets.fromLTRB(28,28,28,24),children:[
      Center(child:Container(
        width:signup?92:140,height:signup?92:140,
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(signup?22:30),
          boxShadow:const[BoxShadow(color:Color(0x33000000),blurRadius:30,offset:Offset(0,16)),
            BoxShadow(color:Color(0x14FFC531),blurRadius:44,offset:Offset(0,10))]),
        child:ClipRRect(borderRadius:BorderRadius.circular(signup?22:30),
          child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover)))),
      const SizedBox(height:18),
      const Center(child:Text('MiddleSchools',
        style:TextStyle(fontSize:37,fontWeight:FontWeight.w900,letterSpacing:-1))),
      const SizedBox(height:6),
      if(signup) ...[
        const Center(child:Text('Built for students. Built for the future.',
          style:TextStyle(color:MsColors.muted,fontSize:15))),
        const SizedBox(height:8),
        Center(child:Row(mainAxisSize:MainAxisSize.min,children:[
          for(final col in [MsColors.red,MsColors.yellow,MsColors.green])
            Container(width:44,height:3,color:col)])),
      ] else
        Center(child:Row(mainAxisSize:MainAxisSize.min,children:[
          for(final e in [('Learn',MsColors.yellow),('Grow',MsColors.red),('Succeed',MsColors.green)]) ...[
            Container(width:7,height:7,decoration:BoxDecoration(color:e.$2,shape:BoxShape.circle)),
            const SizedBox(width:7),
            Text(e.$1,style:const TextStyle(color:MsColors.muted,fontSize:16)),
            const SizedBox(width:12),
          ],
        ])),
      const SizedBox(height:34),
      if(!signup) ...[
        const Text('Welcome back',style:TextStyle(fontSize:33,fontWeight:FontWeight.w900,letterSpacing:-0.7)),
        const SizedBox(height:6),
        const Text('Log in to your school community.',
          style:TextStyle(color:MsColors.muted,fontSize:16)),
        const SizedBox(height:26),
        label('Email'),
        TextField(controller:email,keyboardType:TextInputType.emailAddress,
          autofillHints:const [AutofillHints.email],textInputAction:TextInputAction.next,
          decoration:field('Enter your email',ExpoIcons.mail_outline)),
        const SizedBox(height:18),
        label('Password'),
        passwordField('Enter your password'),
        const SizedBox(height:12),
        Align(alignment:Alignment.centerRight,child:InkWell(
          onTap:()=>showForgotPassword(c),
          child:Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
            const Text('Forgot password?',style:TextStyle(fontWeight:FontWeight.w700)),
            const SizedBox(height:3),
            Row(mainAxisSize:MainAxisSize.min,children:[
              for(final col in [MsColors.yellow,MsColors.red,MsColors.green])
                Container(width:38,height:3,color:col)]),
          ]))),
        const SizedBox(height:22),
        Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),
            boxShadow:const[BoxShadow(color:Color(0x33000000),blurRadius:20,offset:Offset(0,10))]),
          child:SizedBox(width:double.infinity,child:FilledButton(
            style:FilledButton.styleFrom(backgroundColor:MsColors.black,
              foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:19),
              shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),
            onPressed:busy?null:submit,
            child:Stack(alignment:Alignment.center,children:[
              const Positioned(right:-30,bottom:-40,width:110,height:44,
                child:MsArcs(height:44)),
              Text(busy?'Please wait...':'Log In',
                style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
            ])))),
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
        MsCard(padding:const EdgeInsets.all(20),radius:24,
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Container(width:48,height:48,
                decoration:const BoxDecoration(color:Color(0xFFFFF0C2),shape:BoxShape.circle),
                child:const Icon(ExpoIcons.person_add_outlined)),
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
            TextField(controller:name,autofillHints:const [AutofillHints.name],
              textInputAction:TextInputAction.next,textCapitalization:TextCapitalization.words,
              decoration:field('e.g. Adaeze Okafor',ExpoIcons.person_outline)),
            const SizedBox(height:16),
            label('Email'),
            TextField(controller:email,keyboardType:TextInputType.emailAddress,
          autofillHints:const [AutofillHints.email],textInputAction:TextInputAction.next,
              decoration:field('you@example.com',ExpoIcons.mail_outline)),
            const SizedBox(height:16),
            label('Password'),
            passwordField('Create a password'),
            const SizedBox(height:16),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                label('School'),
                DropdownButtonFormField<String>(value:school,isExpanded:true,
                  decoration:field('Choose school',ExpoIcons.apartment_outlined),
                  items:[for(final s in schools)
                    DropdownMenuItem(value:'$s',child:Text('$s',overflow:TextOverflow.ellipsis))],
                  onChanged:(v)=>setState(()=>school=v)),
              ])),
              const SizedBox(width:12),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                label('Class'),
                DropdownButtonFormField<String>(value:classLevel,isExpanded:true,
                  decoration:field('Choose your class',ExpoIcons.menu_book_outlined),
                  items:[for(final cl in classes)
                    DropdownMenuItem(value:cl,child:Text(cl))],
                  onChanged:(v)=>setState(()=>classLevel=v)),
              ])),
            ]),
            const SizedBox(height:14),
            const Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Icon(ExpoIcons.info_outline,color:MsColors.green,size:19),SizedBox(width:8),
              Expanded(child:Text('Only the 68 secondary schools in Saki, Oyo State',
                style:TextStyle(color:MsColors.muted))),
            ]),
            const SizedBox(height:16),
            Container(padding:const EdgeInsets.fromLTRB(4,4,12,4),
              decoration:msCardDecoration(c,radius:16,color:const Color(0xFFFFF6DC)),
              child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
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
              ])),
            const SizedBox(height:12),
            Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),
                boxShadow:acceptedTerms
                  ?const[BoxShadow(color:Color(0x33000000),blurRadius:20,offset:Offset(0,10))]
                  :const[]),
              child:SizedBox(width:double.infinity,child:FilledButton(
                style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                  foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:18),
                  shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),
                onPressed:(busy||!acceptedTerms)?null:submit,
                child:Text(busy?'Please wait...':'Create account',
                  style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900))))),
          ])),
        const SizedBox(height:18),
        Center(child:InkWell(onTap:()=>setState(()=>signup=false),
          child:const Text('Already have an account? Log in',
            style:TextStyle(fontWeight:FontWeight.w900)))),
        const SizedBox(height:10),
        const Center(child:Text('MiddleSchools \u2022 Saki, Oyo State',
          style:TextStyle(color:MsColors.muted))),
      ],
      const SizedBox(height:30),
      const MsArcs(height:72),
    ]))])));
}
