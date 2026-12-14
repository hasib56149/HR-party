import 'package:flutter/material.dart';

void main() {
  runApp(HRPartyApp());
}

class HRPartyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: HRPartyHome(),
    );
  }
}

class HRPartyHome extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A0A4A), Color(0xFF12001F), Color(0xFF000000)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              SizedBox(height: 20),
              Text("HR", style: TextStyle(fontSize: 16, color: Colors.white, letterSpacing: 4)),
              SizedBox(height: 10),
              Container(
                width: 160, height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Color(0xFFFFD700), width: 4),
                  color: Color(0xFF3A0A5E),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text("👑", style: TextStyle(fontSize: 28)),
                      Text("HR", style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Color(0xFFFFD700))),
                      Text("PARTY", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 3)),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 15),
              Text("HR PARTY", style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 2)),
              Text("VOICE  •  CHAT  •  CONNECT", style: TextStyle(fontSize: 13, color: Color(0xFFFFD700), letterSpacing: 2)),
              Text("Party Together, Anytime, Anywhere.", style: TextStyle(fontSize: 14, color: Colors.white70)),
              Spacer(),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 25),
                child: SizedBox(
                  width: double.infinity, height: 55,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Color(0xFFFFD700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => SignUpPage()));
                    },
                    child: Text("Let's Party", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
                  ),
                ),
              ),
              SizedBox(height: 12),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 25),
                child: SizedBox(
                  width: double.infinity, height: 55,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Color(0xFF6A1B9A), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => SignUpPage()));
                    },
                    child: Text("Login", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                ),
              ),
              SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _iconItem("🎤", "Live Voice"),
                  _iconItem("🎉", "Party Rooms"),
                  _iconItem("👥", "Make Friends"),
                ],
              ),
              SizedBox(height: 15),
              Text("Made for Fun • Made for You", style: TextStyle(color: Colors.white54, fontSize: 12)),
              SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconItem(String emoji, String label) {
    return Column(children: [
      Container(width: 50, height: 50, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(15)), child: Center(child: Text(emoji, style: TextStyle(fontSize: 24)))),
      SizedBox(height: 5),
      Text(label, style: TextStyle(color: Colors.white, fontSize: 11)),
    ]);
  }
}

class SignUpPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF12001F),
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, leading: IconButton(icon: Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context))),
      body: Padding(
        padding: EdgeInsets.all(25),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Create Account", style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white)),
              Text("Join HR PARTY and start partying!", style: TextStyle(color: Colors.white70)),
              SizedBox(height: 30),
              _textField("Full Name", "Enter your name", Icons.person),
              SizedBox(height: 15),
              _textField("Phone / Email", "Enter phone or email", Icons.phone),
              SizedBox(height: 15),
              _textField("Password", "Create password", Icons.lock, isPassword: true),
              SizedBox(height: 25),
              SizedBox(
                width: double.infinity, height: 55,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Color(0xFFFFD700), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                  onPressed: () {},
                  child: Text("Sign Up", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
                ),
              ),
              SizedBox(height: 20),
              Center(child: Text("Already have an account? Login", style: TextStyle(color: Color(0xFFFFD700)))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _textField(String label, String hint, IconData icon, {bool isPassword = false}) {
    return TextField(
      obscureText: isPassword,
      style: TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label, hintText: hint, hintStyle: TextStyle(color: Colors.white38),
        prefixIcon: Icon(icon, color: Color(0xFFFFD700)),
        filled: true, fillColor: Colors.white10,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
      ),
    );
  }
}
