#!/bin/bash
########## Declare Variables

        declare -f tsga
        declare -f count
        declare -f temp
        declare -f shmmax
        declare -f shmall
        declare -f memlock
        declare -f hugepage
        declare -f granulesize


        export filesysctl=/tmp/sysctl_limits.txt
        export filelimit=/tmp/sysctl_limits.txt
        host=$(hostname)
        echo $host
        tsga=0
        granulesize=0


###########Calculatee Total SGA value of all databases on this server + 4*granule size of one db in mb

export ORAENV_ASK=NO
for ORACLE_SID in `ps -ef|grep pmon|grep -v grep|awk -F_ '{print $3}'`
do
echo $ORACLE_SID
. oraenv
count=$(sqlplus -s "/ as sysdba" <<e1
set pages 0 head off feed off
set pagesize 0 feedback off verify off heading off echo off;
select sum(value)/1024/1024 mb from v\$sga
/
e1
)

####calculate GRANULE_SIZE only for 1 database in bytes
if [ $granulesize -eq 0 ]
then
granulesize=$(sqlplus -s "/ as sysdba" <<e1
set pages 0 head off feed off
set pagesize 0 feedback off verify off heading off echo off;
select (GRANULE_SIZE/1024/1024)*4 mb from V\$SGA_DYNAMIC_COMPONENTS where rownum=1
/
e1
)
fi

cd /tmp
touch sysctl_limits.txt

#       echo $granulesize
        temp=$count
        tsga=$(echo "$tsga + $temp"|bc)
done
        echo total SGA = $tsga mb
        echo Granule size of one db = $granulesize mb
        tsga=$(echo "$tsga + $granulesize"|bc)
        tsga=$(echo "$tsga * 1024 * 1024"|bc)
        echo total SGA + granule size =  $tsga  bytes



##########Calculate shmmax and shmall shmmin and set the parameter

        mem_bytes=$(awk '/MemTotal:/ { printf "%0.f",$2 * 1024}' /proc/meminfo)
        echo total ram = $mem_bytes bytes

#       shmmax=$(echo "$mem_bytes * 0.90" | bc | cut -f 1 -d '.')
        shmmax=$(echo "$tsga"|bc)
        echo shmmax value = $shmmax bytes

#       shmall=$(expr $mem_bytes / $(getconf PAGE_SIZE))
        shmall=$(echo "$tsga" / $(getconf PAGE_SIZE)|bc)
        echo shmall value = $shmall bytes

        memlock=$(echo "$mem_bytes/1024 * 0.90" | bc | cut -f 1 -d '.')
        echo memlock value = $memlock kb


#####update shmmax

        sed -i '/[^#]/ s/\(^.*kernel.shmmax.*$\)/#\ \1/' $filesysctl

        if grep -o "kernel.shmmax" $filesysctl > /dev/null
        then
                sed  -i "0,/.* kernel.shmmax.*/s/.*kernel.shmmax.*/kernel.shmmax = $shmmax\n&/" $filesysctl
        else
                echo "kernel.shmmax = $shmmax" >> $filesysctl
        fi


#####update shmall

        sed -i '/[^#]/ s/\(^.*kernel.shmall.*$\)/#\ \1/' $filesysctl

        if grep -o "kernel.shmall" $filesysctl > /dev/null
        then
                sed  -i "0,/.* kernel.shmall.*/s/.*kernel.shmall.*/kernel.shmall = $shmall\n&/" $filesysctl
        else
                echo "kernel.shmall = $shmall" >> $filesysctl
        fi

#######Calculate hugepage and update
        . ./hugepages_settings.sh
        hugepage=$NUM_PG
        echo $hugepage
        echo $NUM_PG

        sed -i '/[^#]/ s/\(^.*vm.nr_hugepages.*$\)/#\ \1/' $filesysctl

        if grep -o "vm.nr_hugepages" $filesysctl > /dev/null
        then
                sed  -i "0,/.* vm.nr_hugepages.*/s/.*vm.nr_hugepages.*/vm.nr_hugepages = $hugepage\n&/" $filesysctl
        else
                echo "vm.nr_hugepages = $hugepage" >> $filesysctl
        fi




###########Update hard mamlock and soft mamlock in limit.conf



        sed -i '/[^#]/ s/\(^.*hard   memlock.*$\)/#\ \1/' $filelimit

        if grep -o "oracle   hard   memlock" $filelimit > /dev/null
        then
                sed  -i "0,/.* oracle   hard   memlock.*/s/.*oracle   hard   memlock.*/oracle   hard   memlock = $memlock\n&/" $filelimit
        else
                echo "oracle   hard   memlock = $memlock" >> $filelimit
        fi


                sed -i '/[^#]/ s/\(^.*oracle   soft   memlock.*$\)/#\ \1/' $filelimit

        if grep -o "oracle   soft   memlock" $filelimit > /dev/null
        then
                sed  -i "0,/.* oracle   soft   memlock.*/s/.*oracle   soft   memlock.*/oracle   soft   memlock = $memlock\n&/" $filelimit
        else
                echo "oracle   soft   memlock = $memlock" >> $filelimit
        fi

