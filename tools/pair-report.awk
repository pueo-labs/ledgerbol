# Compare B minus A within each pair, before taking a median. The input is
# the six-column raw timing stream from one pair run, in acquisition order.
function fail(reason) {
    print "FAIL: " reason > "/dev/stderr"
    bad = 1
    exit 1
}
function median(key,    n,i,j,v,a) {
    n = size[key]
    for (i=1; i<=n; i++) {
        v = samples[key,i]
        for (j=i; j>1 && a[j-1]>v; j--) a[j]=a[j-1]
        a[j]=v
    }
    return (a[int((n+1)/2)] + a[int((n+2)/2)]) / 2
}
BEGIN {
    FS=","
    if (pairs !~ /^[1-9][0-9]*$/ || pairs < 2 || pairs > 100 || pairs%2) fail("invalid pair count")
    split("LOAD INGEST POST SORT INV COMMIT TOTAL WALL", phases, " ")
}
NR == 1 && $0 == "suite,arm,rep,item,metric,value" {next}
{
    r = int(count/16)+1
    phase = phases[count%8+1]
    arm = (int(count/8)%2 == (r-1)%2) ? "A" : "B"
    metric = (phase == "WALL") ? "close_wall_ms" : "phase_ms"
    if (NF!=6 || $1!="pair" || $2!=arm || $3 !~ /^[1-9][0-9]*$/ || $3!=r || $4!=phase || $5!=metric ||
        $6 !~ /^[0-9]+$/ || length($6)>9 || r>pairs) fail("unexpected timing row " NR)
    value[r,phase,arm] = $6+0
    count++
}
END {
    if (bad) exit 1
    if (count!=pairs*16) fail("incomplete timing matrix")
    for (i=1; i<=8; i++) {
        p=phases[i]
        for (r=1; r<=pairs; r++) {
            delta=value[r,p,"B"]-value[r,p,"A"]
            order=(r%2)?"AB":"BA"
            samples[p,++size[p]]=delta
            samples[p order,++size[p order]]=delta
        }
        med[p]=median(p)
        ab[p]=median(p "AB")
        ba[p]=median(p "BA")
        # Rank only the six phases, keeping ties in the original phase order.
        j=i
        if (i<=6) {
            while (j>1 && med[rank[j-1]]<med[p]) {
                rank[j]=rank[j-1]
                j--
            }
        }
        rank[j]=p
    }
    if (wall_only) {
        print "PAIR wall-only median B minus A (ms), by run order"
        p="WALL"
        label="unresolved"
        if (ab[p]>=10 && ba[p]>=10) label="slower"
        if (ab[p]<=-10 && ba[p]<=-10) label="faster"
        printf "%s all=%g AB=%g BA=%g %s\n",p,med[p],ab[p],ba[p],label
        printf "DIAGNOSIS unresolved reason=wall-only wall=%s\n",label
        exit 0
    }
    print "PAIR median B minus A (ms), by run order"
    slower_cnt=0
    slower_phase=""
    for (i=1; i<=8; i++) {
        p=rank[i]
        label="unresolved"
        if (ab[p]>=10 && ba[p]>=10) label="slower"
        if (ab[p]<=-10 && ba[p]<=-10) label="faster"
        if (i<=6 && label=="slower") {
            slower_cnt++
            if (slower_cnt==1) slower_phase=p
        }
        printf "%s all=%g AB=%g BA=%g %s\n",p,med[p],ab[p],ba[p],label
    }
    if (slower_cnt==0) {
        print "DIAGNOSIS unresolved reason=none"
    } else if (slower_cnt==1) {
        if (rank[1]==slower_phase && med[rank[2]]<med[rank[1]]) {
            printf "DIAGNOSIS phase=%s\n",slower_phase
        } else {
            print "DIAGNOSIS unresolved reason=tie"
        }
    } else if (med[rank[1]]==med[rank[2]]) {
        print "DIAGNOSIS unresolved reason=tie"
    } else {
        print "DIAGNOSIS unresolved reason=multiple"
    }
}
