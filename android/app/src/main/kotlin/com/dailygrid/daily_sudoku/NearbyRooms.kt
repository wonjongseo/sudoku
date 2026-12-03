package com.dailygrid.daily_sudoku

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

/** Advertise public room endpoint only. The encryption key is never advertised. */
class NearbyRooms(context:Context) {
    private val manager=context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val main=Handler(Looper.getMainLooper())
    private val type="_daily-sudoku._tcp."
    private var registration:NsdManager.RegistrationListener?=null
    private var discovery:NsdManager.DiscoveryListener?=null
    private var callback:MethodChannel.Result?=null
    private var generation=0
    private val queue=ArrayDeque<NsdServiceInfo>()
    private val found=mutableListOf<Map<String,Any>>()
    private var resolving=false

    fun advertise(port:Int):Boolean{
        stopAdvertising()
        val listener=object:NsdManager.RegistrationListener{
            override fun onServiceRegistered(info:NsdServiceInfo){}
            override fun onServiceUnregistered(info:NsdServiceInfo){}
            override fun onRegistrationFailed(info:NsdServiceInfo,error:Int){}
            override fun onUnregistrationFailed(info:NsdServiceInfo,error:Int){}
        }
        return try{
            val info=NsdServiceInfo().apply{
                serviceName="Sudoku-"+UUID.randomUUID().toString().take(8)
                serviceType=type;setPort(port)
            }
            registration=listener
            manager.registerService(info,NsdManager.PROTOCOL_DNS_SD,listener)
            true
        }catch(_:Exception){registration=null;false}
    }
    fun stopAdvertising(){
        registration?.let{try{manager.unregisterService(it)}catch(_:Exception){}}
        registration=null
    }
    fun discover(result:MethodChannel.Result){
        if(callback!=null){result.success(emptyList<Any>());return}
        callback=result;found.clear();queue.clear();resolving=false
        val ticket=++generation
        val listener=object:NsdManager.DiscoveryListener{
            override fun onDiscoveryStarted(serviceType:String){}
            override fun onDiscoveryStopped(serviceType:String){}
            override fun onStartDiscoveryFailed(serviceType:String,error:Int){main.post{if(ticket==generation)finish()}}
            override fun onStopDiscoveryFailed(serviceType:String,error:Int){}
            override fun onServiceLost(info:NsdServiceInfo){}
            override fun onServiceFound(info:NsdServiceInfo){main.post{
                if(ticket==generation&&callback!=null&&queue.size<12){queue.add(info);resolveNext(ticket)}
            }}
        }
        discovery=listener
        try{manager.discoverServices(type,NsdManager.PROTOCOL_DNS_SD,listener)}
        catch(_:Exception){finish();return}
        main.postDelayed({if(ticket==generation)finish()},5000)
    }
    @Suppress("DEPRECATION")
    private fun resolveNext(ticket:Int){
        if(resolving||queue.isEmpty()||callback==null||ticket!=generation)return
        resolving=true
        val info=queue.removeFirst()
        try{
            manager.resolveService(info,object:NsdManager.ResolveListener{
                override fun onResolveFailed(serviceInfo:NsdServiceInfo,error:Int){main.post{
                    if(ticket==generation){resolving=false;resolveNext(ticket)}
                }}
                override fun onServiceResolved(serviceInfo:NsdServiceInfo){main.post{
                    if(ticket==generation&&callback!=null){
                        val host=serviceInfo.host?.hostAddress
                        val port=serviceInfo.port
                        if(host!=null&&port in 1..65535&&found.none{it["host"]==host&&it["port"]==port}){
                            found.add(mapOf("name" to serviceInfo.serviceName,"host" to host,"port" to port))
                        }
                        resolving=false;resolveNext(ticket)
                    }
                }}
            })
        }catch(_:Exception){resolving=false;resolveNext(ticket)}
    }
    private fun finish(){
        val result=callback?:return
        callback=null;generation++
        discovery?.let{try{manager.stopServiceDiscovery(it)}catch(_:Exception){}}
        discovery=null;queue.clear();resolving=false
        result.success(found.toList())
    }
    fun close(){stopAdvertising();finish()}
}
