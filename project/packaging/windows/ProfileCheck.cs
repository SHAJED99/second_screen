using System;
using System.Xml;
class ProfileCheck {
 public static int Main(){
  var doc=new XmlDocument();
  doc.LoadXml("<vdd_settings><monitors><count>1</count></monitors><gpu>keep</gpu><global><g_refresh_rate>90</g_refresh_rate></global><resolutions>"+String.Concat(System.Linq.Enumerable.Repeat("<resolution/>",5))+"</resolutions></vdd_settings>");
  MttSetup.Configure(doc);
  if(doc.SelectNodes("//resolution").Count!=193 || doc.SelectSingleNode("//gpu").InnerText!="keep" || doc.SelectNodes("//g_refresh_rate").Count!=0 || !doc.OuterXml.Contains("TabBridge MttVDD profile v1"))return 1;
  doc.SelectSingleNode("//count").InnerText="2";
  try{ MttSetup.Configure(doc);return 2; }catch(Exception){Console.WriteLine("Profile test passed");}
  return 0;
 }
}
